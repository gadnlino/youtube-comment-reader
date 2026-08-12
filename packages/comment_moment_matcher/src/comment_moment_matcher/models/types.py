from __future__ import annotations

from dataclasses import asdict, dataclass, field
from enum import Enum
from typing import Any, Optional


class TranscriptErrorCode(str, Enum):
    NO_CAPTIONS_EN = "NO_CAPTIONS_EN"
    BLOCKED = "BLOCKED"
    TIMEOUT = "TIMEOUT"
    PARSE_ERROR = "PARSE_ERROR"
    NETWORK = "NETWORK"
    UNKNOWN = "UNKNOWN"


class TranscriptStatus(str, Enum):
    READY = "ready"
    PENDING = "pending"
    CLAIMABLE = "claimable"
    COOLDOWN = "cooldown"


class MatchMethod(str, Enum):
    EXPLICIT_TIMESTAMP = "explicit_timestamp"
    SEMANTIC_MATCH = "semantic_match"
    NO_RELIABLE_MATCH = "no_reliable_match"


@dataclass
class TranscriptSegment:
    text: str
    start: float
    duration: float

    @property
    def end(self) -> float:
        return self.start + self.duration

    def to_dict(self) -> dict[str, Any]:
        return asdict(self)


@dataclass
class TranscriptChunk:
    start: float
    end: float
    text: str

    def to_dict(self) -> dict[str, Any]:
        return asdict(self)


@dataclass
class Comment:
    text: str
    id: Optional[str] = None
    parent_id: Optional[str] = None
    parent_text: Optional[str] = None
    thread_context: Optional[str] = None

    def to_dict(self) -> dict[str, Any]:
        return asdict(self)


@dataclass
class MatchCandidate:
    start: float
    end: float
    similarity: float
    text: str = ""

    def to_dict(self) -> dict[str, Any]:
        return asdict(self)


@dataclass
class MatchResult:
    comment: str
    method: MatchMethod
    comment_id: Optional[str] = None
    match: Optional[dict[str, Any]] = None
    candidates: list[MatchCandidate] = field(default_factory=list)
    embedding_similarity: Optional[float] = None
    similarity_margin: Optional[float] = None
    final_confidence: Optional[float] = None

    def to_dict(self) -> dict[str, Any]:
        return {
            "comment_id": self.comment_id,
            "comment": self.comment,
            "method": self.method.value,
            "match": self.match,
            "candidates": [c.to_dict() for c in self.candidates],
            "embedding_similarity": self.embedding_similarity,
            "similarity_margin": self.similarity_margin,
            "final_confidence": self.final_confidence,
        }


def format_timestamp(seconds: float) -> str:
    total = max(0, int(round(seconds)))
    h, rem = divmod(total, 3600)
    m, s = divmod(rem, 60)
    if h:
        return f"{h:d}:{m:02d}:{s:02d}"
    return f"{m:02d}:{s:02d}"
