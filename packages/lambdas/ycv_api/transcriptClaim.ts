import { BadRequest, InternalServerError, OK } from "./utils/apiResultUtils";
import {
  InMemorySegmentStore,
  InMemoryTranscriptStore,
  TranscriptClaimService,
  TranscriptErrorCode,
  TranscriptSegment,
} from "./transcripts/claimService";
import { createProductionStores } from "./transcripts/stores";

function buildService(): TranscriptClaimService {
  const prod = createProductionStores();
  const transcriptStore = prod?.transcriptStore ?? new InMemoryTranscriptStore();
  const segmentStore = prod?.segmentStore ?? new InMemorySegmentStore();

  return new TranscriptClaimService(transcriptStore, segmentStore, undefined, async (videoId) => {
    const matcherUrl = process.env.COMMENT_MOMENT_MATCHER_URL;
    if (!matcherUrl) {
      console.info("transcript ready; COMMENT_MOMENT_MATCHER_URL unset", videoId);
      return;
    }
    try {
      await fetch(matcherUrl, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "x-api-key": process.env.COMMENT_MOMENT_MATCHER_API_KEY || "",
        },
        body: JSON.stringify({ action: "prepare", video_id: videoId }),
      });
    } catch (e) {
      console.error("embed prepare invoke failed", videoId, e);
    }
  });
}

const service = buildService();

function parseBody(event: any): any {
  if (!event.body) return {};
  return typeof event.body === "string" ? JSON.parse(event.body) : event.body;
}

export async function main(event: any) {
  try {
    const method = event.httpMethod || event.requestContext?.http?.method || "GET";
    const videoId =
      event.pathParameters?.videoId ||
      event.queryStringParameters?.videoId ||
      parseBody(event).videoId;

    if (!videoId) {
      return BadRequest("videoId is required", true);
    }

    if (method === "GET") {
      const status = await service.getStatus(videoId);
      return OK(
        {
          videoId,
          status: status.status,
          retryAfter: status.retryAfter,
          embeddingStatus: status.record?.embeddingStatus,
          s3Key: status.record?.s3Key,
        },
        true
      );
    }

    const body = parseBody(event);
    const action = body.action || event.pathParameters?.action;
    const resource: string = event.resource || event.rawPath || "";

    if (method === "POST" && (action === "claim" || resource.endsWith("/claim"))) {
      if (!body.claimantId || typeof body.durationSec !== "number") {
        return BadRequest("claimantId and durationSec are required", true);
      }
      const result = await service.claim(videoId, body.claimantId, body.durationSec);
      return OK(result, true);
    }

    if (method === "POST" && (action === "release" || resource.endsWith("/release"))) {
      if (!body.claimantId || !body.errorCode) {
        return BadRequest("claimantId and errorCode are required", true);
      }
      const result = await service.release(
        videoId,
        body.claimantId,
        body.errorCode as TranscriptErrorCode
      );
      return OK(result, true);
    }

    if (method === "PUT" || action === "upload") {
      if (!body.claimantId || !Array.isArray(body.segments)) {
        return BadRequest("claimantId and segments[] are required", true);
      }
      const segments = body.segments as TranscriptSegment[];
      const result = await service.upload(videoId, body.claimantId, segments, {
        isGenerated: body.isGenerated,
      });
      return OK(result, true);
    }

    return BadRequest("Unsupported method/action", true);
  } catch (e) {
    console.error(e);
    return InternalServerError(JSON.stringify(e), true);
  }
}
