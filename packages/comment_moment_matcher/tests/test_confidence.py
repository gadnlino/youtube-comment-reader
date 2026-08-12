from comment_moment_matcher.matching.confidence import assess_confidence
from comment_moment_matcher.models.types import MatchCandidate


def test_strong_margin_is_reliable():
    cands = [
        MatchCandidate(10, 50, 0.82, "a"),
        MatchCandidate(100, 140, 0.40, "b"),
    ]
    result = assess_confidence(cands)
    assert result.reliable is True
    assert abs((result.similarity_margin or 0) - 0.42) < 1e-9
    assert result.final_confidence > 0.5


def test_near_tie_abstains():
    cands = [
        MatchCandidate(10, 50, 0.61, "a"),
        MatchCandidate(100, 140, 0.60, "b"),
        MatchCandidate(200, 240, 0.59, "c"),
    ]
    result = assess_confidence(cands, min_margin=0.05)
    assert result.reliable is False
    assert result.similarity_margin < 0.05
