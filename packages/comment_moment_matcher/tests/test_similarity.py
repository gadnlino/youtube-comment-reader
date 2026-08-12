import numpy as np

from comment_moment_matcher.matching.embeddings import FakeEmbeddingProvider
from comment_moment_matcher.matching.similarity import (
    EmbeddingCache,
    embedding_cache_key,
    embed_chunks,
    rank_chunks,
)
from comment_moment_matcher.models.types import TranscriptChunk


def test_rank_order_and_cache_key(tmp_path):
    provider = FakeEmbeddingProvider()
    chunks = [
        TranscriptChunk(0, 40, "cats and dogs sleeping"),
        TranscriptChunk(20, 60, "production database migration failure"),
        TranscriptChunk(40, 80, "cooking pasta recipes"),
    ]
    matrix = embed_chunks(provider, chunks)
    key = embedding_cache_key("vid1", "en", provider.model_id)
    cache = EmbeddingCache(tmp_path)
    cache.put(key, matrix, meta={"n": len(chunks)})
    loaded = cache.get(key)
    assert loaded is not None
    assert loaded.shape == matrix.shape

    comment_vec = provider.embed(["the production database migration"])[0]
    ranked = rank_chunks(comment_vec, loaded, chunks, top_k=2)
    assert ranked[0].text.startswith("production")
    assert ranked[0].similarity >= ranked[1].similarity


def test_cache_key_sanitizes_model_id():
    key = embedding_cache_key("v", "en", "sentence-transformers/all-MiniLM-L6-v2")
    assert "/" not in key
    assert "en" in key
