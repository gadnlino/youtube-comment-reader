from __future__ import annotations

from typing import Optional, Sequence

import numpy as np

from comment_moment_matcher.matching.confidence import assess_confidence
from comment_moment_matcher.matching.embeddings import EmbeddingProvider
from comment_moment_matcher.matching.similarity import embed_chunks, rank_chunks
from comment_moment_matcher.matching.timestamp_parser import parse_explicit_timestamp
from comment_moment_matcher.models.types import (
    Comment,
    MatchMethod,
    MatchResult,
    TranscriptChunk,
    TranscriptSegment,
    format_timestamp,
)
from comment_moment_matcher.transcript.chunker import chunk_transcript


def _chunk_near(chunks: Sequence[TranscriptChunk], start_sec: float) -> Optional[TranscriptChunk]:
    if not chunks:
        return None
    return min(chunks, key=lambda c: abs(((c.start + c.end) / 2.0) - start_sec))


def match_comment(
    comment: Comment | str,
    *,
    segments: Optional[Sequence[TranscriptSegment]] = None,
    chunks: Optional[Sequence[TranscriptChunk]] = None,
    chunk_embeddings: Optional[np.ndarray] = None,
    provider: Optional[EmbeddingProvider] = None,
    top_k: int = 5,
    chunk_duration_sec: float = 40.0,
    chunk_overlap_sec: float = 20.0,
    min_chars: int = 40,
) -> MatchResult:
    """Match a comment to transcript moments (explicit timestamp or semantic)."""
    if isinstance(comment, str):
        comment = Comment(text=comment)

    text = comment.text or ""
    explicit = parse_explicit_timestamp(text)

    # Extremely short / reply-only comments rarely refer to a specific moment.
    if explicit is None and len(text.strip()) < 12:
        return MatchResult(
            comment_id=comment.id,
            comment=text,
            method=MatchMethod.NO_RELIABLE_MATCH,
            match=None,
            final_confidence=0.0,
        )

    working_chunks: list[TranscriptChunk]
    if chunks is not None:
        working_chunks = list(chunks)
    elif segments is not None:
        working_chunks = chunk_transcript(
            list(segments),
            chunk_duration_sec=chunk_duration_sec,
            chunk_overlap_sec=chunk_overlap_sec,
            min_chars=min_chars,
        )
    else:
        working_chunks = []

    if explicit is not None:
        near = _chunk_near(working_chunks, explicit.start_sec)
        match = {
            "start": explicit.start_sec,
            "timestamp": format_timestamp(explicit.start_sec),
            "confidence": 1.0,
        }
        if near is not None:
            match["end"] = near.end
            match["transcript"] = near.text
        return MatchResult(
            comment_id=comment.id,
            comment=text,
            method=MatchMethod.EXPLICIT_TIMESTAMP,
            match=match,
            candidates=[],
            embedding_similarity=None,
            similarity_margin=None,
            final_confidence=1.0,
        )

    if provider is None:
        raise ValueError("provider is required for semantic matching")
    if not working_chunks:
        return MatchResult(
            comment_id=comment.id,
            comment=text,
            method=MatchMethod.NO_RELIABLE_MATCH,
            match=None,
            final_confidence=0.0,
        )

    if chunk_embeddings is None:
        chunk_embeddings = embed_chunks(provider, working_chunks)
    comment_vec = provider.embed([text])[0]
    candidates = rank_chunks(comment_vec, chunk_embeddings, working_chunks, top_k=top_k)
    assessment = assess_confidence(candidates)

    if not assessment.reliable or not candidates:
        return MatchResult(
            comment_id=comment.id,
            comment=text,
            method=MatchMethod.NO_RELIABLE_MATCH,
            match=None,
            candidates=candidates,
            embedding_similarity=assessment.embedding_similarity,
            similarity_margin=assessment.similarity_margin,
            final_confidence=assessment.final_confidence,
        )

    best = candidates[0]
    return MatchResult(
        comment_id=comment.id,
        comment=text,
        method=MatchMethod.SEMANTIC_MATCH,
        match={
            "start": best.start,
            "end": best.end,
            "timestamp": format_timestamp(best.start),
            "confidence": assessment.final_confidence,
            "transcript": best.text,
        },
        candidates=candidates,
        embedding_similarity=assessment.embedding_similarity,
        similarity_margin=assessment.similarity_margin,
        final_confidence=assessment.final_confidence,
    )
