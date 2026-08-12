from comment_moment_matcher.models.types import TranscriptSegment
from comment_moment_matcher.transcript.chunker import chunk_transcript


def _segs():
    return [
        TranscriptSegment("aaa " * 20, 0, 10),
        TranscriptSegment("bbb " * 20, 10, 10),
        TranscriptSegment("ccc " * 20, 30, 10),
        TranscriptSegment("ddd " * 20, 50, 10),
    ]


def test_chunk_boundaries_and_overlap():
    chunks = chunk_transcript(
        _segs(),
        chunk_duration_sec=40,
        chunk_overlap_sec=20,
        min_chars=10,
    )
    assert chunks
    assert chunks[0].start == 0
    assert chunks[0].end == 40
    assert abs(chunks[1].start - 20) < 1e-6
    assert "aaa" in chunks[0].text
    assert "bbb" in chunks[0].text


def test_min_chars_filters_sparse_windows():
    sparse = [TranscriptSegment("hi", 0, 5), TranscriptSegment("yo", 5, 5)]
    chunks = chunk_transcript(
        sparse,
        chunk_duration_sec=40,
        chunk_overlap_sec=20,
        min_chars=40,
    )
    assert chunks == []


def test_empty_segments():
    assert chunk_transcript([]) == []
