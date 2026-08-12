export type TranscriptStatusName = "ready" | "pending" | "claimable" | "cooldown";

export type TranscriptErrorCode =
  | "NO_CAPTIONS_EN"
  | "BLOCKED"
  | "TIMEOUT"
  | "PARSE_ERROR"
  | "NETWORK"
  | "UNKNOWN";

export interface TranscriptSegment {
  text: string;
  start: number;
  duration: number;
}

export interface TranscriptRecord {
  videoId: string;
  language: string;
  status: "ready" | "pending" | "missing";
  claimedBy?: string;
  claimExpiresAt?: number; // epoch ms
  retryAfter?: number; // epoch ms
  lastError?: TranscriptErrorCode;
  s3Key?: string;
  embeddingStatus?: "none" | "pending" | "ready";
  isGenerated?: boolean;
  updatedAt: number;
}

export interface ClaimTtlConfig {
  baseSec: number;
  perMinuteSec: number;
  minSec: number;
  maxSec: number;
}

export const DEFAULT_CLAIM_TTL: ClaimTtlConfig = {
  baseSec: 45,
  perMinuteSec: 2,
  minSec: 60,
  maxSec: 900,
};

export const NO_CAPTIONS_COOLDOWN_MS = 2 * 60 * 60 * 1000; // 2 hours
export const TRANSIENT_COOLDOWN_MS = 30 * 1000;

export function computeClaimTtlSec(
  durationSec: number,
  cfg: ClaimTtlConfig = DEFAULT_CLAIM_TTL
): number {
  const minutes = Math.max(0, durationSec) / 60;
  const raw = cfg.baseSec + minutes * cfg.perMinuteSec;
  return Math.max(cfg.minSec, Math.min(cfg.maxSec, Math.round(raw)));
}

export function transcriptPk(videoId: string, language = "en"): string {
  return `VIDEO#${videoId}|TRANSCRIPT#${language}`;
}

export interface TranscriptStore {
  get(videoId: string, language?: string): Promise<TranscriptRecord | null>;
  put(record: TranscriptRecord): Promise<void>;
  /** Conditional put for claim: succeeds only if predicate on current record passes. */
  compareAndSet(
    videoId: string,
    language: string,
    predicate: (current: TranscriptRecord | null) => boolean,
    next: TranscriptRecord
  ): Promise<boolean>;
}

export interface SegmentStore {
  put(videoId: string, language: string, segments: TranscriptSegment[]): Promise<string>;
  get(key: string): Promise<TranscriptSegment[] | null>;
}

export class InMemoryTranscriptStore implements TranscriptStore {
  private readonly map = new Map<string, TranscriptRecord>();

  async get(videoId: string, language = "en"): Promise<TranscriptRecord | null> {
    return this.map.get(transcriptPk(videoId, language)) ?? null;
  }

  async put(record: TranscriptRecord): Promise<void> {
    this.map.set(transcriptPk(record.videoId, record.language), { ...record });
  }

  async compareAndSet(
    videoId: string,
    language: string,
    predicate: (current: TranscriptRecord | null) => boolean,
    next: TranscriptRecord
  ): Promise<boolean> {
    const key = transcriptPk(videoId, language);
    const current = this.map.get(key) ?? null;
    if (!predicate(current)) return false;
    this.map.set(key, { ...next });
    return true;
  }
}

export class InMemorySegmentStore implements SegmentStore {
  private readonly map = new Map<string, TranscriptSegment[]>();

  async put(videoId: string, language: string, segments: TranscriptSegment[]): Promise<string> {
    const key = `s3://memory/${videoId}/${language}.json`;
    this.map.set(key, segments);
    return key;
  }

  async get(key: string): Promise<TranscriptSegment[] | null> {
    return this.map.get(key) ?? null;
  }
}

function isClaimActive(record: TranscriptRecord, now: number): boolean {
  return (
    record.status === "pending" &&
    typeof record.claimExpiresAt === "number" &&
    record.claimExpiresAt > now
  );
}

function isInCooldown(record: TranscriptRecord | null, now: number): boolean {
  return !!record?.retryAfter && record.retryAfter > now && record.status !== "ready";
}

export function resolvePublicStatus(
  record: TranscriptRecord | null,
  now = Date.now()
): { status: TranscriptStatusName; retryAfter?: number; claimedBy?: string } {
  if (!record) return { status: "claimable" };
  if (record.status === "ready") return { status: "ready" };
  if (isClaimActive(record, now)) {
    return { status: "pending", claimedBy: record.claimedBy };
  }
  if (isInCooldown(record, now)) {
    return { status: "cooldown", retryAfter: record.retryAfter };
  }
  return { status: "claimable", retryAfter: record.retryAfter };
}

export class TranscriptClaimService {
  constructor(
    private readonly transcriptStore: TranscriptStore,
    private readonly segmentStore: SegmentStore,
    private readonly ttlConfig: ClaimTtlConfig = DEFAULT_CLAIM_TTL,
    private readonly onReady?: (videoId: string) => Promise<void>
  ) {}

  async getStatus(videoId: string, language = "en", now = Date.now()) {
    const record = await this.transcriptStore.get(videoId, language);
    return { ...resolvePublicStatus(record, now), record };
  }

  async claim(
    videoId: string,
    claimantId: string,
    durationSec: number,
    language = "en",
    now = Date.now()
  ) {
    const publicStatus = await this.getStatus(videoId, language, now);
    if (publicStatus.status === "ready") {
      return { result: "ready" as const };
    }
    if (publicStatus.status === "pending") {
      return { result: "pending" as const, claimedBy: publicStatus.claimedBy };
    }
    if (publicStatus.status === "cooldown") {
      return { result: "cooldown" as const, retryAfter: publicStatus.retryAfter };
    }

    const ttlSec = computeClaimTtlSec(durationSec, this.ttlConfig);
    const next: TranscriptRecord = {
      videoId,
      language,
      status: "pending",
      claimedBy: claimantId,
      claimExpiresAt: now + ttlSec * 1000,
      embeddingStatus: "none",
      updatedAt: now,
    };

    const ok = await this.transcriptStore.compareAndSet(
      videoId,
      language,
      (current) => {
        const resolved = resolvePublicStatus(current, now);
        return resolved.status === "claimable";
      },
      next
    );

    if (!ok) {
      const again = await this.getStatus(videoId, language, now);
      if (again.status === "ready") return { result: "ready" as const };
      if (again.status === "pending") return { result: "pending" as const, claimedBy: again.claimedBy };
      if (again.status === "cooldown") return { result: "cooldown" as const, retryAfter: again.retryAfter };
      return { result: "pending" as const };
    }

    return {
      result: "claimed" as const,
      claimExpiresAt: next.claimExpiresAt,
      ttlSec,
    };
  }

  async release(
    videoId: string,
    claimantId: string,
    errorCode: TranscriptErrorCode,
    language = "en",
    now = Date.now()
  ) {
    const current = await this.transcriptStore.get(videoId, language);
    if (!current || current.status !== "pending" || current.claimedBy !== claimantId) {
      return { ok: false as const, reason: "not_claimant" as const };
    }

    const cooldown =
      errorCode === "NO_CAPTIONS_EN" ? NO_CAPTIONS_COOLDOWN_MS : TRANSIENT_COOLDOWN_MS;

    const next: TranscriptRecord = {
      videoId,
      language,
      status: "missing",
      lastError: errorCode,
      retryAfter: now + cooldown,
      embeddingStatus: "none",
      updatedAt: now,
    };
    await this.transcriptStore.put(next);
    return { ok: true as const, retryAfter: next.retryAfter };
  }

  async upload(
    videoId: string,
    claimantId: string,
    segments: TranscriptSegment[],
    meta: { isGenerated?: boolean } = {},
    language = "en",
    now = Date.now()
  ) {
    const current = await this.transcriptStore.get(videoId, language);
    if (
      !current ||
      current.status !== "pending" ||
      current.claimedBy !== claimantId ||
      !current.claimExpiresAt ||
      current.claimExpiresAt <= now
    ) {
      return { ok: false as const, reason: "invalid_claim" as const };
    }
    if (!segments.length) {
      return { ok: false as const, reason: "empty_segments" as const };
    }

    const s3Key = await this.segmentStore.put(videoId, language, segments);
    const next: TranscriptRecord = {
      videoId,
      language,
      status: "ready",
      s3Key,
      isGenerated: meta.isGenerated,
      embeddingStatus: "pending",
      updatedAt: now,
    };
    await this.transcriptStore.put(next);
    if (this.onReady) {
      try {
        await this.onReady(videoId);
        const after = await this.transcriptStore.get(videoId, language);
        if (after?.status === "ready") {
          await this.transcriptStore.put({
            ...after,
            embeddingStatus: "ready",
            updatedAt: Date.now(),
          });
        }
      } catch (e) {
        console.error("onReady / embed pipeline failed", videoId, e);
      }
    }
    return { ok: true as const, s3Key };
  }
}
