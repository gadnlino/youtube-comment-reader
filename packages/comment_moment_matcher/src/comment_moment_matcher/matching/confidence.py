from __future__ import annotations

from dataclasses import dataclass
from typing import Optional, Sequence

from comment_moment_matcher.models.types import MatchCandidate


@dataclass
class ConfidenceAssessment:
    embedding_similarity: Optional[float]
    similarity_margin: Optional[float]
    final_confidence: float
    reliable: bool


def assess_confidence(
    candidates: Sequence[MatchCandidate],
    *,
    min_top_similarity: float = 0.25,
    min_margin: float = 0.05,
    min_final_confidence: float = 0.35,
) -> ConfidenceAssessment:
    """Derive confidence from top similarity and margin (not similarity alone)."""
    if not candidates:
        return ConfidenceAssessment(None, None, 0.0, False)

    top = candidates[0].similarity
    second = candidates[1].similarity if len(candidates) > 1 else 0.0
    margin = top - second

    # Blend absolute score with relative separation; keep in [0, 1].
    final = max(0.0, min(1.0, 0.65 * top + 0.35 * max(0.0, margin) / max(top, 1e-6)))
    if top < 0:
        final = 0.0

    reliable = (
        top >= min_top_similarity
        and margin >= min_margin
        and final >= min_final_confidence
    )
    return ConfidenceAssessment(
        embedding_similarity=float(top),
        similarity_margin=float(margin),
        final_confidence=float(final),
        reliable=reliable,
    )
