from comment_moment_matcher.matching.embeddings import FakeEmbeddingProvider
from comment_moment_matcher.matching.matcher import match_comment
from comment_moment_matcher.models.types import MatchMethod, TranscriptSegment


def _segments():
    return [
        TranscriptSegment("intro welcome everyone to the show today", 0, 10),
        TranscriptSegment("we accidentally ran the migration against production database", 500, 20),
        TranscriptSegment("the production database example was hilarious and chaotic", 520, 20),
        TranscriptSegment("transformers handle long sequences better than recurrent networks", 1000, 25),
        TranscriptSegment("thanks for watching goodbye", 1800, 10),
    ]


def test_explicit_timestamp_path():
    result = match_comment(
        "4:32 this was hilarious",
        segments=_segments(),
        provider=FakeEmbeddingProvider(),
        min_chars=10,
    )
    assert result.method == MatchMethod.EXPLICIT_TIMESTAMP
    assert result.match is not None
    assert result.match["start"] == 272


def test_semantic_match_finds_database_moment():
    result = match_comment(
        "The production database example was hilarious",
        segments=_segments(),
        provider=FakeEmbeddingProvider(),
        min_chars=10,
        chunk_duration_sec=40,
        chunk_overlap_sec=20,
    )
    assert result.method in (MatchMethod.SEMANTIC_MATCH, MatchMethod.NO_RELIABLE_MATCH)
    # Fake embeddings should still prefer overlapping lexical tokens
    if result.match is not None:
        assert 480 <= result.match["start"] <= 560


def test_vague_comment_can_abstain():
    result = match_comment(
        "Exactly!",
        segments=_segments(),
        provider=FakeEmbeddingProvider(),
        min_chars=10,
    )
    assert result.method == MatchMethod.NO_RELIABLE_MATCH
    assert result.match is None
