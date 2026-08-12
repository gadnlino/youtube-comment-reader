## Context

The main app already fetches YouTube comments (TypeScript lambdas + Flutter UI) and runs Python NLP for sentiment. Official YouTube Data API does **not** expose an easy key-only transcript endpoint for arbitrary public videos. Cloud/datacenter IPs (including AWS Lambda) are commonly blocked when scraping YouTube’s unofficial caption endpoints.

This change builds the **full vertical** needed to answer:

> Given a timestamped YouTube transcript and a natural-language comment, how accurately can we infer the moment of the video the commenter is referring to?

Architecture principle: **hybrid client fetch + server match**, with a **global single-flight transcript cache** so only one client worldwide fetches captions for a given video (English canonical), then all users reuse the stored transcript and chunk embeddings.

## Goals / Non-Goals

**Goals:**

- End-to-end comment→timestamp matching with overlapping transcript chunks and embedding similarity.
- Prefer explicit timestamps in comments when present; otherwise semantic match with top-N candidates and honest `no_reliable_match`.
- **Hybrid caption acquisition:** Flutter client fetches YouTube captions (device IP); AWS never scrapes timedtext on bare Lambda egress.
- **Global cache once per video (English):** on video open, check server status; if missing, atomically **claim** → fetch → upload; other clients wait/poll.
- Claim failures (block, network, parse, etc.) **must release** the claim so another client can try.
- No English captions / captions disabled: release claim and apply a **large cooldown (at least a couple of hours)** so clients stop hammering impossible videos.
- Claim TTL **parameterized by video duration** (server-computed, clamped).
- Matcher hosted as **CPU Lambda** (Docker/ECR pattern like sentiment analysis), with pluggable embeddings (MiniLM-class first).
- Canonical segment schema `{ text, start, duration }` plus metadata; chunk embeddings computed once when transcript becomes `ready`.
- Evaluation harness on labeled examples (±10/30/60s, top-3, no-match detection).
- Optional CLI for local matcher debugging against already-cached or fixture transcripts (not the production caption source of truth).
- **Explicit unit tests for every feature area** (matcher/chunking/timestamp/confidence, claim/cache API, Flutter claim orchestration and caption-error mapping, eval metrics). A feature is not complete until its unit tests pass.

**Non-Goals:**

- Downloading/analyzing video or audio frames (multimodal deferred).
- Reply/parent-context matching (data model fields only for now).
- SageMaker GPU / Bedrock embeddings as the v1 default (interfaces reserved for later).
- Residential proxy or hosted caption API as the primary path (fallback later if client fetch proves insufficient, especially for Flutter Web).
- Hard-coded absolute similarity thresholds presented as universal truth.
- Translating non-English captions into English in v1 (require an English track instead). Comment→English translation for matching may come later.

## Decisions

### 1. Scope: full hybrid + claim/cache + matcher (option A)

**Choice:** Implement the production-shaped system in this change—not a local-only fetch experiment.

```text
Flutter (on video open)
  → GET transcript status
  → claim / fetch EN captions / upload   (only if winner)
  → comments UI continues as today

Backend
  → Dynamo status + claim lease
  → S3 (or equivalent) transcript blob
  → trigger chunk + embed once on ready

Matcher Lambda (CPU)
  → match comment(s) using cached chunk embeddings
```

Local `youtube-transcript-api` / CLI remains a **dev/eval aid**, not the path real users rely on.

### 2. Language stack split

| Component | Language | Role |
|-----------|----------|------|
| Matcher + chunking + embeddings + eval | Python | `packages/comment_moment_matcher`, Lambda container |
| Transcript status / claim / release / upload API | TypeScript (extend `ycv_api` or sibling) | Fits existing API Gateway + Dynamo cache patterns |
| Caption fetch + claim orchestration | Flutter/Dart | Device IP → YouTube; then upload to API |

**Rationale:** Keep NLP where the repo already does ML (Python); keep coordination next to existing Dynamo-backed API; keep YouTube scrape off AWS ASN.

### 3. Preferred production architecture: hybrid + global single-flight

```text
┌──────────────────────────────┐
│ Flutter                      │
│  check status → claim?       │
│  if won: fetch EN timedtext  │
│  PUT transcript / RELEASE    │
└──────────────┬───────────────┘
               │
               ▼
┌──────────────────────────────┐
│ API (claim coordination)     │
│  Dynamo: status + lease      │
│  S3: segments JSON           │
└──────────────┬───────────────┘
               │ on ready
               ▼
┌──────────────────────────────┐
│ Matcher Lambda               │
│  chunk → embed (once)        │
│  match comments (many)       │
│  no YouTube egress           │
└──────────────────────────────┘
```

**Why not server-side scrape:** YouTube commonly returns `RequestBlocked` / `IpBlocked` from AWS IPs for unofficial caption endpoints.  
**Why not every client uploads:** wasteful and increases ban surface; transcript is a property of the video.  
**Why global single uploader:** one successful EN transcript serves everyone.

### 4. English-only canonical transcript

**Choice:** Store and match against **English** captions only.

Keying:

```text
pk: VIDEO#<video_id>
sk: TRANSCRIPT#en
```

Client preference when fetching:

1. Manual English track  
2. Auto-generated English track  
3. Otherwise `NO_CAPTIONS_EN` → release + long cooldown  

Non-English comments: v1 may still embed as-is (evaluation will tell); **later** translate comments to English before embedding so they align with EN chunks. Do not maintain per-language transcript rows in v1.

### 5. Transcript lifecycle: claim, release, cooldown

**States:**

```text
claimable ──claim──▶ pending ──PUT success──▶ ready
    ▲                   │
    │                   ├── RELEASE (any failure)
    │                   └── claim TTL expiry (crash safety)
    │
    └── claimable again (immediately or after retry_after)
```

**APIs (conceptual):**

| API | Behavior |
|-----|----------|
| `GET /transcripts/{videoId}` | Return `ready` (+ locator), `pending` (+ poll hint), or `claimable` (+ `retry_after` if cooling down) |
| `POST /transcripts/{videoId}/claim` | Atomic lease; body includes `duration_sec` (and client/claim id). Server sets `claim_expires_at` from TTL formula. Returns `claimed` \| `pending` \| `ready` \| `cooldown` |
| `PUT /transcripts/{videoId}` | Accept segments only from current claimant before expiry → persist blob → `ready` → enqueue/run chunk+embed |
| `POST /transcripts/{videoId}/release` | Claimant reports failure → clear lease → set `last_error` + `retry_after` |

**Failure policy:**

- **Any** claimant failure (blocked, timeout, parse error, user navigates away after partial work, etc.) → **release claim** (explicit release preferred; TTL is backup).
- Failures are **retryable** by other clients after release—**except** paced by `retry_after`.
- **`NO_CAPTIONS` / `NO_CAPTIONS_EN`:** still release, but set a **large cooldown ≥ 2 hours** (configurable; default at least a couple of hours) so the world does not retry every video open.
- Transient errors: short `retry_after` (e.g. tens of seconds) to dampen stampedes, then claimable again.

**Claim TTL (server-computed from duration):**

```text
claim_ttl_sec = clamp(
  base_ttl_sec + (duration_sec / 60) * per_minute_sec,
  min_ttl_sec,
  max_ttl_sec
)
```

Illustrative defaults (tunable config, not sacred): `base=45`, `per_minute=2`, `min=60`, `max=600–900`. Clients must not dictate TTL unilaterally.

**On video open (Flutter):**

1. Load comments as today (non-blocking).  
2. `GET` transcript status for `videoId`.  
3. If `ready` → matching available (embeddings may already exist).  
4. If `pending` → poll with backoff; do not fetch.  
5. If `claimable` → `POST claim`; if won, fetch EN captions; `PUT` or `RELEASE`.  
6. If `cooldown` → do not fetch; soft-disable moment matching until later.

### 6. Storage layout

Reuse existing AWS patterns (API Gateway, Dynamo cache table concepts, Lambda):

| Data | Store |
|------|--------|
| Status, claim lease, `retry_after`, language meta, S3 pointer, embedding status | DynamoDB |
| Full segment list JSON | S3 (transcripts can be large) |
| Chunk embeddings (per video + model id) | S3 or Dynamo per product constraints; compute once on `ready` |

Matcher loads **cached chunk embeddings** by `video_id` (+ model id). Match requests should not re-upload the full transcript every time.

### 7. Matcher hosting: CPU Lambda first

**Choice:** Host matching (and post-upload chunk/embed) on **CPU Lambda** container, same operational family as `sentiment_analysis`.

```text
EmbeddingProvider
  ├── LocalSentenceTransformers  (v1 default — MiniLM / e5-small class)
  ├── BedrockEmbeddings          (later)
  ├── SageMakerEmbeddings        (later; real-time GPU if ever needed)
  └── OpenAIEmbeddings           (later)
```

Notes:

- Standard Lambda has **no GPU**; SageMaker Serverless Inference is also CPU-only. Do not block on GPU.
- Keep models small for Lambda image/RAM/cold starts; reuse warmup patterns.
- Provider interface makes later swaps possible without rewriting match logic.

### 8. Caption fetch on client (not AWS)

Flutter implements the unofficial caption flow (InnerTube/player → timedtext → parse to canonical segments). Prefer a thin Dart module with clear errors mapped to release `error_code`s.

Python `youtube-transcript-api` may still be used in tests/fixtures/eval seeding, but **production fetch is client-side**.

Server-side residential proxy / hosted transcript API remain **documented fallbacks** (especially Flutter Web / systematic client failure)—not v1 primary.

### 9. Chunking strategy

Time-based overlapping windows:

| Parameter | Initial value | Notes |
|-----------|---------------|-------|
| `chunk_duration_sec` | 40 | Spoken “moment” context |
| `chunk_overlap_sec` | 20 | Boundary safety |
| `min_chars` | ~40 | Drop empty/sparse windows |

Chunk: `{ start, end, text }`. Tunable for evaluation ablations.

### 10. Matching pipeline

```text
comment
  → explicit timestamp?
       yes → method=explicit_timestamp
       no  → embed comment (EN transcript space; comment MT later)
            → cosine vs cached chunk embeddings
            → top N + margin-based confidence
            → optional LLM rerank after retrieval quality is known
```

Confidence fields stay separate: `embedding_similarity`, `similarity_margin`, `final_confidence`; allow `no_reliable_match`.

Comment model keeps optional `parent_id` / `parent_text` / `thread_context` for future reply-aware matching.

### 11. Package / surface layout

```text
packages/comment_moment_matcher/     # Python matcher + chunker + embeddings + eval
packages/lambdas/...                 # claim/status/upload API + matcher Lambda wiring
packages/frontend/...                # claim→fetch→upload on video open
```

Eval dataset + metrics remain under the Python package. CLI can match using a `video_id` whose transcript is already `ready`, or fixture JSON.

### 12. Evaluation

Hand-labeled JSON with `expected_start_sec` / `no_match` / `visual` labels. Metrics: ±10/±30/±60s hits, top-3 within ±30s, no-match detection; ablations for chunk size and embedding model.

Fixtures may bypass live claim/fetch so matcher quality can be measured independently of YouTube flakiness.

### 13. Testing standard

**Choice:** Every feature shipped in this change MUST have **explicit unit tests that pass**.

Coverage expectations (minimum):

| Area | Unit-test focus |
|------|-----------------|
| Chunker | boundaries, overlap, min-length filtering |
| Timestamp parser | clock forms + common phrases |
| Similarity / confidence | ranking order, margin, `no_reliable_match` |
| Claim/cache API | atomic claim race, release, TTL expiry, `NO_CAPTIONS_EN` ≥2h cooldown, reject upload without claim |
| Caption fetch module | EN preference, typed errors (mock HTTP; no live YouTube required) |
| Flutter orchestration | status→claim→upload/release branches with fakes |
| Eval metrics | ±tolerances, top-3, no-match detection on fixtures |

Live YouTube calls are not required for unit tests; use mocks/fixtures. Integration/eval against real videos is separate and optional.

**Done means:** relevant unit suites are green in CI or local test commands for Python, API/TS, and Flutter as applicable.

## Risks / Trade-offs

| Risk | Mitigation |
|------|------------|
| Regressions in claim races / release | Mandatory unit tests before merge |
| AWS timedtext IP blocks | Never scrape from bare Lambda; client fetch only |
| Duplicate fetches under race | Atomic Dynamo claim; losers poll |
| Claimant crash holds video forever | Claim TTL expiry returns to claimable |
| Claimant blocked / fetch fails | Mandatory release; another client may claim |
| No EN captions retry storm | Release + **≥2h cooldown** (`retry_after`) |
| Malicious/garbage global transcript | Auth’d upload; schema/sanity checks; later overwrite/admin re-fetch if needed |
| Flutter Web CORS | Soft-fail or later proxy/hosted fallback; mobile-first |
| Unofficial YouTube API breakage in app | Isolate Dart fetch module; error codes → release |
| PT/other comments vs EN captions | Eval honesty; later comment→EN translation |
| Lambda embedding size/cold start | MiniLM/e5-small class; warmup; swap provider later |
| Scope larger than pure research spike | Still ship matcher eval early; claim/cache unblocks real data path |

## Migration Plan

Greenfield feature path inside this change:

1. Canonical models + chunker + matcher + eval (Python).  
2. Transcript status/claim/release/upload API + Dynamo/S3.  
3. Flutter video-open orchestration (claim→fetch EN→PUT/RELEASE).  
4. On `ready`, chunk+embed once; match API uses cache.  
5. Wire UI affordance for matched timestamps when confidence allows.

Rollback: feature-flag moment matching and transcript claim path; unused tables/prefixes can remain inert.

## Open Questions

1. Exact default TTL knobs (`base`, `per_minute`, `min`, `max`) after first device timings.  
2. Exact `NO_CAPTIONS_EN` cooldown default (floor **2 hours**; 24h also acceptable—pick in implementation config).  
3. Whether chunk+embed runs inline on `PUT` or async after upload (inline simpler for v1 if within Lambda timeout).  
4. Default embedding model within the small-CPU class (MiniLM vs multilingual e5-small) given EN transcripts + possibly non-EN comments before MT exists.  
5. Policy for overwriting an existing `ready` transcript (v1: immutable unless admin/version bump).  
6. Flutter Web strategy timing (defer vs same-release fallback).
