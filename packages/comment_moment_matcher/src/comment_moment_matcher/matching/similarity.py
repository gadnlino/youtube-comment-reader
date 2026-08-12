from __future__ import annotations

import json
from pathlib import Path
from typing import Optional, Sequence

import numpy as np

from comment_moment_matcher.matching.embeddings import EmbeddingProvider
from comment_moment_matcher.models.types import MatchCandidate, TranscriptChunk


def l2_normalize(matrix: np.ndarray) -> np.ndarray:
    norms = np.linalg.norm(matrix, axis=1, keepdims=True)
    norms = np.maximum(norms, 1e-12)
    return matrix / norms


def cosine_similarity_matrix(query: np.ndarray, docs: np.ndarray) -> np.ndarray:
    """query: (1, d) or (d,), docs: (n, d) — returns (n,) similarities."""
    q = np.asarray(query, dtype=np.float32)
    if q.ndim == 1:
        q = q.reshape(1, -1)
    d = np.asarray(docs, dtype=np.float32)
    qn = l2_normalize(q)
    dn = l2_normalize(d)
    return (dn @ qn.T).reshape(-1)


def rank_chunks(
    comment_embedding: np.ndarray,
    chunk_embeddings: np.ndarray,
    chunks: Sequence[TranscriptChunk],
    *,
    top_k: int = 5,
) -> list[MatchCandidate]:
    if len(chunks) == 0:
        return []
    if chunk_embeddings.shape[0] != len(chunks):
        raise ValueError("chunk_embeddings rows must match chunks length")
    sims = cosine_similarity_matrix(comment_embedding, chunk_embeddings)
    order = np.argsort(-sims)[:top_k]
    return [
        MatchCandidate(
            start=chunks[i].start,
            end=chunks[i].end,
            similarity=float(sims[i]),
            text=chunks[i].text,
        )
        for i in order
    ]


def embedding_cache_key(video_id: str, language: str, model_id: str) -> str:
    safe_model = model_id.replace("/", "__")
    return f"{video_id}::{language}::{safe_model}"


class EmbeddingCache:
    """Filesystem cache for chunk embedding matrices."""

    def __init__(self, root: Path) -> None:
        self.root = Path(root)
        self.root.mkdir(parents=True, exist_ok=True)

    def _paths(self, key: str) -> tuple[Path, Path]:
        base = self.root / key
        return base.with_suffix(".npy"), base.with_suffix(".meta.json")

    def get(self, key: str) -> Optional[np.ndarray]:
        npy, meta = self._paths(key)
        if not npy.exists():
            return None
        return np.load(npy)

    def put(self, key: str, matrix: np.ndarray, *, meta: Optional[dict] = None) -> None:
        npy, meta_path = self._paths(key)
        np.save(npy, matrix)
        meta_path.write_text(json.dumps(meta or {}, indent=2), encoding="utf-8")


def embed_chunks(
    provider: EmbeddingProvider,
    chunks: Sequence[TranscriptChunk],
) -> np.ndarray:
    if not chunks:
        return np.zeros((0, 1), dtype=np.float32)
    return provider.embed([c.text for c in chunks])
