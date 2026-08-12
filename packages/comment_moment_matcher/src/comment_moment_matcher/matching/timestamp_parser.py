from __future__ import annotations

import re
from dataclasses import dataclass
from typing import Optional


_CLOCK_RE = re.compile(
    r"(?<!\d)(?:(?P<h>\d{1,2}):)?(?P<m>\d{1,2}):(?P<s>\d{2})(?!\d)"
)
_AT_CLOCK_RE = re.compile(
    r"\b(?:at|around|about)\s+(?:(?P<h>\d{1,2}):)?(?P<m>\d{1,2}):(?P<s>\d{2})\b",
    re.IGNORECASE,
)
_MINUTES_RE = re.compile(
    r"\b(?:at|around|about)\s+(?P<n>\d{1,3})\s*(?:minutes?|mins?|min)\b",
    re.IGNORECASE,
)


@dataclass(frozen=True)
class ExplicitTimestamp:
    start_sec: float
    raw: str


def _to_seconds(h: Optional[str], m: str, s: str) -> float:
    hours = int(h) if h else 0
    minutes = int(m)
    seconds = int(s)
    if minutes > 59 or seconds > 59:
        # Allow M:SS where M can be >= 60 only when no hour component? Keep strict.
        if h is not None and minutes > 59:
            raise ValueError("invalid clock")
    return float(hours * 3600 + minutes * 60 + seconds)


def parse_explicit_timestamp(text: str) -> Optional[ExplicitTimestamp]:
    """Return the first explicit timestamp found in comment text, if any."""
    if not text:
        return None

    m = _AT_CLOCK_RE.search(text)
    if m:
        try:
            sec = _to_seconds(m.group("h"), m.group("m"), m.group("s"))
            return ExplicitTimestamp(start_sec=sec, raw=m.group(0))
        except ValueError:
            pass

    m = _MINUTES_RE.search(text)
    if m:
        minutes = int(m.group("n"))
        return ExplicitTimestamp(start_sec=float(minutes * 60), raw=m.group(0))

    m = _CLOCK_RE.search(text)
    if m:
        try:
            sec = _to_seconds(m.group("h"), m.group("m"), m.group("s"))
            return ExplicitTimestamp(start_sec=sec, raw=m.group(0))
        except ValueError:
            return None

    return None
