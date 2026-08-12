# Comment moment matcher Lambda

## Deploy (preferred)

From repo root — all images + CDK:

```bash
npm run deploy:all
```

Matcher only:

```bash
npm run deploy:matcher
SKIP_CDK=1 npm run deploy:matcher   # build/push only
```

## Unit tests

```bash
cd packages/lambdas/comment_moment_matcher
EMBEDDING_PROVIDER=fake PYTHONPATH=../../comment_moment_matcher/src:. python3 -m pytest -q
```

## Env

- `EMBEDDING_PROVIDER=local|fake`
- `EMBEDDING_MODEL=sentence-transformers/all-MiniLM-L6-v2`
- `TRANSCRIPT_BUCKET_NAME` — load/store segments & embeddings (no YouTube egress)
- `COMMENT_MOMENT_MATCHER_API_KEY` — Function URL auth header `x-api-key`
- `MATCHER_IMAGE_DIGEST` — set by `infra/deploy-with-matcher.sh` for CDK

## Actions

- `{ "action": "ping" }` — warmup
- `{ "action": "prepare", "video_id": "..." }` — chunk+embed from S3 segments
- `{ "comment": "...", "video_id": "..." }` — match using cached embeddings
- `{ "comment": "...", "segments": [...] }` — match with inline segments (tests/dev)
