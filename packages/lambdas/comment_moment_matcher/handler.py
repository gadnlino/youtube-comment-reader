"""
AWS Lambda handler for comment ↔ transcript moment matching.
Does not call YouTube; loads cached EN segments/embeddings from S3 or request body.
"""

from __future__ import annotations

import json
import os
import sys
from pathlib import Path
from typing import Any, Optional

import numpy as np

# Allow importing the sibling library when packaged into the image.
_LIB = Path(__file__).resolve().parents[2] / "comment_moment_matcher" / "src"
_ALT = Path("/var/task/comment_moment_matcher_src")
for candidate in (_LIB, _ALT):
    if candidate.exists() and str(candidate) not in sys.path:
        sys.path.insert(0, str(candidate))

from comment_moment_matcher.matching.embeddings import (  # noqa: E402
    FakeEmbeddingProvider,
    LocalSentenceTransformersProvider,
)
from comment_moment_matcher.matching.matcher import match_comment  # noqa: E402
from comment_moment_matcher.matching.similarity import embed_chunks  # noqa: E402
from comment_moment_matcher.models.types import (  # noqa: E402
    Comment,
    TranscriptChunk,
    TranscriptSegment,
)
from comment_moment_matcher.transcript.chunker import chunk_transcript  # noqa: E402


def _provider():
    if os.environ.get("EMBEDDING_PROVIDER", "local") == "fake":
        return FakeEmbeddingProvider()
    return LocalSentenceTransformersProvider(
        os.environ.get("EMBEDDING_MODEL", "sentence-transformers/all-MiniLM-L6-v2")
    )


def _model_id() -> str:
    return os.environ.get("EMBEDDING_MODEL", "sentence-transformers/all-MiniLM-L6-v2")


def _response(status: int, body: dict[str, Any]) -> dict[str, Any]:
    return {
        "statusCode": status,
        "headers": {
            "Content-Type": "application/json",
            "Access-Control-Allow-Origin": "*",
        },
        "body": json.dumps(body),
    }


def _check_api_key(event: dict[str, Any]) -> Optional[dict[str, Any]]:
    expected = os.environ.get("COMMENT_MOMENT_MATCHER_API_KEY") or os.environ.get(
        "SENTIMENT_ANALYSIS_API_KEY"
    )
    if not expected:
        return None
    headers = event.get("headers") or {}
    # Function URL / API Gateway may lower-case headers
    api_key = headers.get("x-api-key") or headers.get("X-Api-Key")
    if api_key != expected:
        return _response(403, {"error": "Unauthorized"})
    return None


def _s3_client():
    import boto3

    return boto3.client("s3", region_name=os.environ.get("AWS_REGION"))


def _bucket() -> str:
    return os.environ.get("TRANSCRIPT_BUCKET_NAME", "")


def _segments_key(video_id: str, language: str = "en") -> str:
    return f"transcripts/{video_id}/{language}/segments.json"


def _embeddings_key(video_id: str, language: str = "en") -> str:
    safe = _model_id().replace("/", "__")
    return f"transcripts/{video_id}/{language}/embeddings/{safe}.json"


def load_segments_from_s3(video_id: str, language: str = "en") -> list[TranscriptSegment]:
    bucket = _bucket()
    if not bucket:
        raise ValueError("TRANSCRIPT_BUCKET_NAME not set")
    obj = _s3_client().get_object(Bucket=bucket, Key=_segments_key(video_id, language))
    payload = json.loads(obj["Body"].read().decode("utf-8"))
    return [
        TranscriptSegment(
            text=str(s.get("text", "")),
            start=float(s.get("start", 0)),
            duration=float(s.get("duration", 0)),
        )
        for s in payload.get("segments", [])
    ]


def save_embeddings_to_s3(
    video_id: str,
    chunks: list[TranscriptChunk],
    matrix: np.ndarray,
    language: str = "en",
) -> str:
    bucket = _bucket()
    if not bucket:
        raise ValueError("TRANSCRIPT_BUCKET_NAME not set")
    key = _embeddings_key(video_id, language)
    body = {
        "video_id": video_id,
        "language": language,
        "model_id": _model_id(),
        "chunks": [
            {"text": c.text, "start": c.start, "end": c.end, "index": i}
            for i, c in enumerate(chunks)
        ],
        "embeddings": matrix.astype(np.float32).tolist(),
    }
    _s3_client().put_object(
        Bucket=bucket,
        Key=key,
        Body=json.dumps(body).encode("utf-8"),
        ContentType="application/json",
    )
    return f"s3://{bucket}/{key}"


def load_embeddings_from_s3(
    video_id: str, language: str = "en"
) -> tuple[list[TranscriptChunk], np.ndarray]:
    bucket = _bucket()
    if not bucket:
        raise ValueError("TRANSCRIPT_BUCKET_NAME not set")
    obj = _s3_client().get_object(Bucket=bucket, Key=_embeddings_key(video_id, language))
    payload = json.loads(obj["Body"].read().decode("utf-8"))
    chunks = [
        TranscriptChunk(
            text=str(c.get("text", "")),
            start=float(c.get("start", 0)),
            end=float(c.get("end", 0)),
        )
        for c in payload.get("chunks", [])
    ]
    matrix = np.asarray(payload.get("embeddings", []), dtype=np.float32)
    return chunks, matrix


def prepare_video(video_id: str, segments: Optional[list[TranscriptSegment]] = None) -> dict[str, Any]:
    segs = segments if segments is not None else load_segments_from_s3(video_id)
    chunks = chunk_transcript(segs)
    provider = _provider()
    matrix = embed_chunks(provider, chunks)
    uri = None
    if _bucket():
        uri = save_embeddings_to_s3(video_id, chunks, matrix)
    return {
        "video_id": video_id,
        "chunk_count": len(chunks),
        "embeddings_uri": uri,
        "model_id": _model_id(),
    }


def lambda_handler(event: dict[str, Any], context: Any) -> dict[str, Any]:
    try:
        denied = _check_api_key(event)
        if denied is not None:
            return denied

        if "body" in event:
            body = json.loads(event["body"]) if isinstance(event["body"], str) else event["body"]
        else:
            body = event

        # Warmup / ping
        if body.get("action") == "ping" or body.get("comments") == ["ping"]:
            return _response(200, {"ok": True, "service": "comment_moment_matcher"})

        if body.get("action") == "prepare":
            video_id = body.get("video_id") or body.get("videoId")
            if not video_id:
                return _response(400, {"error": "video_id is required for prepare"})
            segments_raw = body.get("segments")
            segments = None
            if isinstance(segments_raw, list) and segments_raw:
                segments = [
                    TranscriptSegment(
                        text=str(s.get("text", "")),
                        start=float(s.get("start", 0)),
                        duration=float(s.get("duration", 0)),
                    )
                    for s in segments_raw
                ]
            result = prepare_video(video_id, segments)
            return _response(200, result)

        comment = body.get("comment")
        if not comment or not isinstance(comment, (str, dict)):
            return _response(400, {"error": "comment is required"})

        if isinstance(comment, dict):
            comment_text = comment.get("text") or ""
            comment_id = comment.get("id")
        else:
            comment_text = comment
            comment_id = body.get("comment_id")

        video_id = body.get("video_id") or body.get("videoId")
        chunks = None
        chunk_embeddings = None
        segments: list[TranscriptSegment] = []

        segments_raw = body.get("segments") or []
        if isinstance(segments_raw, list) and segments_raw:
            segments = [
                TranscriptSegment(
                    text=str(s.get("text", "")),
                    start=float(s.get("start", 0)),
                    duration=float(s.get("duration", 0)),
                )
                for s in segments_raw
            ]
        elif video_id and _bucket():
            # Prefer cached embeddings; fall back to segments.
            try:
                chunks, chunk_embeddings = load_embeddings_from_s3(video_id)
            except Exception:
                segments = load_segments_from_s3(video_id)

        if not segments and chunks is None and not body.get("allow_empty"):
            return _response(400, {"error": "segments or video_id with cache required"})

        result = match_comment(
            Comment(text=comment_text, id=comment_id),
            segments=segments or None,
            chunks=chunks,
            chunk_embeddings=chunk_embeddings,
            provider=_provider(),
            top_k=int(body.get("top_k", 5)),
            min_chars=int(body.get("min_chars", 40)),
        )
        return _response(200, result.to_dict())
    except Exception as e:  # noqa: BLE001
        print(f"matcher error: {e}")
        return _response(500, {"error": str(e)})
