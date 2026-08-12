## 1. Matcher package scaffold

- [x] 1.1 Create `packages/comment_moment_matcher` layout (`src/comment_moment_matcher/{transcript,matching,models,eval}`, `tests/`, `data/eval/`)
- [x] 1.2 Add Python dependency manifest with `numpy`, `sentence-transformers`, pytest (and optional `youtube-transcript-api` for fixtures/dev only)
- [x] 1.3 Define core models: transcript segment, chunk, comment (optional parent/thread fields), match candidate, match result, transcript status/error codes
- [x] 1.4 Add a runnable unit-test command for the package; keep the suite green as features land

## 2. Chunking and matching core

- [x] 2.1 Implement overlapping time-window chunker (defaults 40s / 20s / min chars)
- [x] 2.2 Unit tests for chunker: boundaries, overlap, aggregation, min-length filtering (**must pass**)
- [x] 2.3 Define `EmbeddingProvider` + local Sentence Transformers implementation (MiniLM or e5-small class)
- [x] 2.4 Implement cosine top-N ranking and embedding cache keyed by video id + `en` + model id
- [x] 2.5 Unit tests for ranking order and cache key reuse (**must pass**; embeddings may be mocked)
- [x] 2.6 Implement explicit timestamp parser and prefer it in the match pipeline (`explicit_timestamp`)
- [x] 2.7 Unit tests for clock forms and common phrases (**must pass**)
- [x] 2.8 Add confidence helpers (`embedding_similarity`, margin, `final_confidence`) and `no_reliable_match`
- [x] 2.9 Unit tests for strong-margin vs tie → abstention behavior (**must pass**)
- [x] 2.10 Expose a library entrypoint to match comment(s) given segments or precomputed chunk embeddings
- [x] 2.11 Unit tests for end-to-end match entrypoint with fixture segments (**must pass**)

## 3. Evaluation harness

- [x] 3.1 Create a small hand-labeled JSON dataset (semantic, explicit, vague, visual, multi-mention) with fixture transcripts
- [x] 3.2 Implement metrics: ±10/±30/±60s, top-3 within ±30s, no-match detection
- [x] 3.3 Unit tests for metric calculations on synthetic predictions (**must pass**)
- [x] 3.4 Add eval CLI and run at least one chunk-size/overlap ablation; record notes under the package

## 4. Transcript claim/cache backend

- [x] 4.1 Design DynamoDB item shape for `VIDEO#id` / `TRANSCRIPT#en` (status, claim fields, `retry_after`, S3 pointer, embedding status)
- [x] 4.2 Implement `GET` transcript status API (`ready` | `pending` | `claimable` | `cooldown`)
- [x] 4.3 Implement atomic `POST` claim with server-computed duration-based TTL (clamped min/max)
- [x] 4.4 Implement `POST` release: clear lease; short `retry_after` for transient errors; **≥2 hour** cooldown for `NO_CAPTIONS_EN`
- [x] 4.5 Implement `PUT` upload accepted only from valid unexpired claimant; store segments in S3; mark `ready`
- [x] 4.6 On ready, invoke chunk+embed pipeline once and persist chunk embeddings for the matcher model
- [x] 4.7 Add CDK/infra wiring for table/bucket/env permissions as needed
- [x] 4.8 Unit tests (**must pass**): claim race (one winner), release clears lease, TTL expiry → claimable, reject upload without claim, `NO_CAPTIONS_EN` cooldown ≥2h, transient vs no-captions `retry_after`

## 5. Matcher Lambda

- [x] 5.1 Package matcher as Docker/ECR Lambda (CPU) following sentiment-analysis patterns
- [x] 5.2 Implement match API that loads cached EN chunk embeddings by `video_id` (no YouTube egress)
- [x] 5.3 Unit tests for handler request validation and match response shape with mocked embedding store (**must pass**)
- [x] 5.4 Wire warmup/config consistent with existing ML Lambda practices
- [x] 5.5 Feature-flag or route from `ycv_api` / Function URL as appropriate

## 6. Flutter client: claim → fetch → upload

- [x] 6.1 On video open, query transcript status before any caption fetch (comments load remains non-blocking)
- [x] 6.2 Implement EN caption fetch module (prefer manual EN, else auto EN; typed errors including `NO_CAPTIONS_EN`)
- [x] 6.3 Unit tests for caption fetch module with mocked HTTP (**must pass**): EN preference, `NO_CAPTIONS_EN`, blocked/parse errors
- [x] 6.4 If claimable: claim with `duration_sec`; on win fetch captions; `PUT` on success or `RELEASE` on any failure
- [x] 6.5 If pending: poll with backoff without fetching; if cooldown: skip fetch and soft-disable moment matching
- [x] 6.6 Unit tests for orchestration with fakes (**must pass**): ready skips fetch; pending does not fetch; claim win → upload; fetch failure → release; cooldown skips fetch
- [x] 6.7 Integrate match results into comments UI when transcript/embeddings are ready (deep-link or show timestamp; respect `no_reliable_match`)

## 7. Hardening and follow-ups (same change if time; else immediately after)

- [x] 7.1 Verify claim TTL expiry recovers crashed claimants (unit or focused integration test; **must pass**)
- [x] 7.2 Document config knobs: TTL formula, no-captions cooldown (≥2h), chunk params, embedding model id
- [x] 7.3 Optional: stub Bedrock/OpenAI embedding provider behind the same interface (not required for v1 default)
- [x] 7.4 Optional: LLM reranker behind a flag after embedding-only eval looks promising

## 8. Testing gate

- [x] 8.1 All Python matcher/chunker/confidence/eval unit tests pass
- [x] 8.2 All claim/cache API unit tests pass
- [x] 8.3 All matcher Lambda handler unit tests pass
- [x] 8.4 All Flutter caption-fetch and claim-orchestration unit tests pass
- [x] 8.5 Document how to run each suite in the package/README or change notes
