# Comment Moment Matcher

Python library to match YouTube comments to transcript moments (explicit timestamps or embeddings).

## Setup

```bash
cd packages/comment_moment_matcher
python -m venv .venv
source .venv/bin/activate
pip install -e ".[dev]"
```

## Unit tests

```bash
cd packages/comment_moment_matcher
pytest -q
```

## Eval CLI

```bash
python -m comment_moment_matcher.cli --dataset data/eval/sample_dataset.json --ablate
```

## Config knobs (see design)

| Knob | Default | Notes |
|------|---------|-------|
| `chunk_duration_sec` | 40 | Semantic window length |
| `chunk_overlap_sec` | 20 | Overlap between windows |
| `min_chars` | 40 | Drop sparse chunks |
| Embedding model | `all-MiniLM-L6-v2` (runtime) / `FakeEmbeddingProvider` (tests) | Pluggable |
| Claim TTL | `clamp(45 + duration_min*2, 60, 900)` | Server-side |
| `NO_CAPTIONS_EN` cooldown | ≥ 2 hours | After release |

Production caption fetch is client-side (Flutter); this package focuses on chunk/match/eval.
