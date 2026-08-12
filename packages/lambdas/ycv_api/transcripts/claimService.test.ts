import { describe, expect, it } from "vitest";
import {
  InMemorySegmentStore,
  InMemoryTranscriptStore,
  NO_CAPTIONS_COOLDOWN_MS,
  TranscriptClaimService,
  computeClaimTtlSec,
} from "./claimService";

function service() {
  return new TranscriptClaimService(new InMemoryTranscriptStore(), new InMemorySegmentStore());
}

describe("computeClaimTtlSec", () => {
  it("clamps and scales with duration", () => {
    expect(computeClaimTtlSec(0)).toBe(60);
    expect(computeClaimTtlSec(60 * 60)).toBeGreaterThan(60);
    expect(computeClaimTtlSec(60 * 60 * 24)).toBe(900);
  });
});

describe("TranscriptClaimService", () => {
  it("allows only one winner on concurrent claims", async () => {
    const store = new InMemoryTranscriptStore();
    const segments = new InMemorySegmentStore();
    const svc = new TranscriptClaimService(store, segments);
    const a = svc.claim("vid", "client-a", 600);
    const b = svc.claim("vid", "client-b", 600);
    const [ra, rb] = await Promise.all([a, b]);
    const results = [ra.result, rb.result];
    expect(results.filter((r) => r === "claimed")).toHaveLength(1);
    expect(results.filter((r) => r === "pending" || r === "claimed")).toHaveLength(2);
  });

  it("releases claim and applies long cooldown for NO_CAPTIONS_EN", async () => {
    const svc = service();
    const now = Date.now();
    const claimed = await svc.claim("vid", "c1", 120, "en", now);
    expect(claimed.result).toBe("claimed");
    const released = await svc.release("vid", "c1", "NO_CAPTIONS_EN", "en", now);
    expect(released.ok).toBe(true);
    expect((released.retryAfter ?? 0) - now).toBeGreaterThanOrEqual(NO_CAPTIONS_COOLDOWN_MS);

    const status = await svc.getStatus("vid", "en", now + 60_000);
    expect(status.status).toBe("cooldown");

    const afterCooldown = await svc.getStatus("vid", "en", now + NO_CAPTIONS_COOLDOWN_MS + 1);
    expect(afterCooldown.status).toBe("claimable");
  });

  it("uses shorter cooldown for transient errors", async () => {
    const svc = service();
    const now = Date.now();
    await svc.claim("vid", "c1", 120, "en", now);
    const released = await svc.release("vid", "c1", "BLOCKED", "en", now);
    expect(released.ok).toBe(true);
    expect((released.retryAfter ?? 0) - now).toBeLessThan(NO_CAPTIONS_COOLDOWN_MS);
  });

  it("rejects upload without valid claim", async () => {
    const svc = service();
    const res = await svc.upload("vid", "stranger", [{ text: "hi", start: 0, duration: 1 }]);
    expect(res.ok).toBe(false);
  });

  it("accepts upload from claimant and marks ready", async () => {
    const svc = service();
    const now = Date.now();
    await svc.claim("vid", "c1", 120, "en", now);
    const up = await svc.upload(
      "vid",
      "c1",
      [{ text: "hello world", start: 0, duration: 2 }],
      { isGenerated: true },
      "en",
      now
    );
    expect(up.ok).toBe(true);
    const status = await svc.getStatus("vid", "en", now);
    expect(status.status).toBe("ready");
  });

  it("returns claimable after claim TTL expiry (crash recovery)", async () => {
    const svc = service();
    const now = Date.now();
    const claimed = await svc.claim("vid", "c1", 0, "en", now); // min ttl 60s
    expect(claimed.result).toBe("claimed");
    const pending = await svc.getStatus("vid", "en", now + 10_000);
    expect(pending.status).toBe("pending");
    const expired = await svc.getStatus("vid", "en", now + 61_000);
    expect(expired.status).toBe("claimable");
  });
});
