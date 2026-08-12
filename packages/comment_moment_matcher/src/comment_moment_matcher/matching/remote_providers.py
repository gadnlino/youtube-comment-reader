"""Optional remote embedding providers (stubs for later wiring)."""

from __future__ import annotations

from typing import Sequence

import numpy as np

from comment_moment_matcher.matching.embeddings import EmbeddingProvider


class BedrockEmbeddingProvider(EmbeddingProvider):
    """Stub: wire to Bedrock InvokeModel when enabled.

    Not the v1 default. Raises until credentials/model id are configured.
    """

    def __init__(self, model_id: str = "amazon.titan-embed-text-v2:0") -> None:
        self._model_id = f"bedrock:{model_id}"

    @property
    def model_id(self) -> str:
        return self._model_id

    def embed(self, texts: Sequence[str]) -> np.ndarray:
        raise NotImplementedError(
            "BedrockEmbeddingProvider is a stub; set EMBEDDING_PROVIDER=local for v1"
        )


class OpenAIEmbeddingProvider(EmbeddingProvider):
    """Stub: wire to OpenAI embeddings API when enabled."""

    def __init__(self, model_id: str = "text-embedding-3-small") -> None:
        self._model_id = f"openai:{model_id}"

    @property
    def model_id(self) -> str:
        return self._model_id

    def embed(self, texts: Sequence[str]) -> np.ndarray:
        raise NotImplementedError(
            "OpenAIEmbeddingProvider is a stub; set EMBEDDING_PROVIDER=local for v1"
        )
