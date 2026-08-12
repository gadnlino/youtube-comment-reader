## Why

YouTube comments often refer to specific moments in a video, but locating those moments manually is slow and unreliable. This change builds comment→timestamp matching end-to-end: clients fetch English captions once per video (avoiding AWS IP blocks on unofficial caption endpoints), the server caches the transcript globally, and a CPU matcher Lambda ranks moments via embeddings.

## What Changes

- Add a Python matcher package (chunking, embeddings, explicit timestamps, confidence / `no_reliable_match`, evaluation harness).
- Add backend transcript **status / claim / release / upload** APIs with DynamoDB lease state and S3 (or equivalent) segment storage—**one global English transcript per video**.
- On Flutter video open: check cache; if missing, atomically claim → fetch EN captions on-device → upload or release on failure.
- Release the claim on any fetch failure so another client can retry; apply a **≥2 hour cooldown** when no English captions exist.
- Compute chunk embeddings once when a transcript becomes `ready`; match comments via CPU Lambda without scraping YouTube from AWS.
- Prefer explicit timestamps in comments when present; otherwise semantic top-N matching with separate similarity vs confidence.
- Keep optional parent/thread fields on the comment model for later reply-aware matching (not implemented now).
- Require **explicit unit tests for every feature area** in this change; implementation is not done until those suites pass.
- Defer LLM reranking, Bedrock/SageMaker embedding providers, comment→EN translation, and proxy/hosted caption fallbacks except as reserved extension points.

## Capabilities

### New Capabilities

- `transcript-retrieval`: Client-side fetch of English timestamped YouTube captions (text, start, duration, generated vs manual) without downloading video/audio; map failures to typed errors for claim release.
- `transcript-claim-cache`: Global single-flight transcript cache with status, atomic claim, mandatory release on failure, duration-based claim TTL, and long cooldown for missing English captions.
- `transcript-chunking`: Transform caption segments into configurable overlapping time windows suitable for semantic matching.
- `comment-moment-matching`: Infer the most likely video moment for a comment via explicit timestamps or embedding similarity against cached transcript chunks, preserving top-N candidates and allowing no-match outcomes.
- `match-evaluation`: Measure matching quality on a labeled dataset (tolerance windows, top-K accuracy, no-match detection), including fixture-based runs independent of live YouTube fetch.
- `feature-unit-testing`: Each capability above SHALL have explicit unit tests that pass before the related work is considered complete.

### Modified Capabilities

<!-- None — no existing main-spec requirement deltas; this introduces new capabilities. -->

## Impact

- New Python package `packages/comment_moment_matcher` (matcher, chunker, embeddings, eval).
- Backend/API and CDK updates for transcript claim cache (Dynamo + object storage) and matcher Lambda (Docker/ECR, similar to sentiment analysis).
- Flutter changes on video-open to orchestrate claim → EN caption fetch → upload/release.
- Dependencies: sentence-transformers (or equivalent) in matcher Lambda; Flutter HTTP client for unofficial caption endpoints; optional `youtube-transcript-api` for fixtures/dev only.
- Risks: unofficial YouTube caption APIs can break; client fetch may fail on some networks; vague/visual comments remain unresolvable; EN-only transcripts vs non-EN comments until translation exists; trust model for first uploader of a global transcript.
