import { BadRequest, InternalServerError, OK } from "./utils/apiResultUtils";

function parseBody(event: any): any {
  if (!event.body) return {};
  return typeof event.body === "string" ? JSON.parse(event.body) : event.body;
}

/**
 * Feature-flagged proxy to the comment moment matcher Function URL.
 * Keeps Flutter talking to API Gateway only.
 */
export async function main(event: any) {
  try {
    if (process.env.COMMENT_MOMENT_MATCHING_ENABLED !== "true") {
      return OK({ enabled: false, matches: [] }, true);
    }

    const matcherUrl = process.env.COMMENT_MOMENT_MATCHER_URL;
    if (!matcherUrl) {
      return InternalServerError("COMMENT_MOMENT_MATCHER_URL not configured", true);
    }

    const body = parseBody(event);
    if (!body.videoId && !body.video_id && !body.segments) {
      return BadRequest("videoId or segments required", true);
    }
    if (!body.comment && !body.comments) {
      return BadRequest("comment or comments[] required", true);
    }

    const comments: Array<{ id?: string; text: string }> = Array.isArray(body.comments)
      ? body.comments
      : [{ id: body.commentId, text: body.comment }];

    const matches = [];
    for (const c of comments) {
      const res = await fetch(matcherUrl, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "x-api-key": process.env.COMMENT_MOMENT_MATCHER_API_KEY || "",
        },
        body: JSON.stringify({
          video_id: body.videoId || body.video_id,
          comment: c,
          segments: body.segments,
          top_k: body.top_k ?? 5,
        }),
      });
      const payload = await res.json();
      matches.push(payload);
    }

    return OK({ enabled: true, matches }, true);
  } catch (e) {
    console.error(e);
    return InternalServerError(JSON.stringify(e), true);
  }
}
