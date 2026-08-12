"""Optional LLM reranker behind a feature flag (not used in v1 default path)."""

from __future__ import annotations

from typing import Sequence

from comment_moment_matcher.models.types import MatchCandidate


def llm_rerank_enabled() -> bool:
    import os

    return os.environ.get("LLM_RERANK_ENABLED", "").lower() in {"1", "true", "yes"}


def rerank_candidates(
    comment: str,
    candidates: Sequence[MatchCandidate],
) -> list[MatchCandidate]:
    """Pass-through stub. Replace with LLM scoring when flag is on and provider exists."""
    if not llm_rerank_enabled():
        return list(candidates)
    # v1: no-op placeholder so callers can import safely.
    return list(candidates)
