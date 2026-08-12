from __future__ import annotations

from comment_moment_matcher.models.types import TranscriptChunk, TranscriptSegment


def chunk_transcript(
    segments: list[TranscriptSegment],
    *,
    chunk_duration_sec: float = 40.0,
    chunk_overlap_sec: float = 20.0,
    min_chars: int = 40,
) -> list[TranscriptChunk]:
    """Build overlapping time windows over caption segments."""
    if chunk_duration_sec <= 0:
        raise ValueError("chunk_duration_sec must be > 0")
    if chunk_overlap_sec < 0:
        raise ValueError("chunk_overlap_sec must be >= 0")
    if chunk_overlap_sec >= chunk_duration_sec:
        raise ValueError("chunk_overlap_sec must be < chunk_duration_sec")
    if not segments:
        return []

    step = chunk_duration_sec - chunk_overlap_sec
    last_end = max(seg.end for seg in segments)
    chunks: list[TranscriptChunk] = []
    start = 0.0

    while start < last_end:
        end = start + chunk_duration_sec
        texts: list[str] = []
        for seg in segments:
            seg_end = seg.end
            if seg_end <= start or seg.start >= end:
                continue
            text = seg.text.strip()
            if text:
                texts.append(text)
        joined = " ".join(texts).strip()
        if len(joined) >= min_chars:
            chunks.append(TranscriptChunk(start=start, end=min(end, last_end), text=joined))
        start += step
        if start >= last_end:
            break

    return chunks
