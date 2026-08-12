# Comment moment matching — config & test notes

## Config knobs

| Knob | Default | Where |
|------|---------|--------|
| Claim TTL | `base=45s + 2s/min`, clamp `[60, 900]` | `claimService.ts` `DEFAULT_CLAIM_TTL` |
| No-captions cooldown | **≥ 2 hours** | `NO_CAPTIONS_COOLDOWN_MS` |
| Transient cooldown | 30s | `TRANSIENT_COOLDOWN_MS` |
| Chunk window / overlap | 40s / 20s | `chunker.py` / matcher defaults |
| Embedding model | `sentence-transformers/all-MiniLM-L6-v2` | Lambda env `EMBEDDING_MODEL` |
| Feature flag | `COMMENT_MOMENT_MATCHING_ENABLED=true` | CDK / matchMoments |

Dynamo item key: `VIDEO#<id>|TRANSCRIPT#en`  
S3 segments: `transcripts/<id>/en/segments.json`  
S3 embeddings: `transcripts/<id>/en/embeddings/<model>.json`

## Deploy matcher image

```bash
npm run deploy:all       # sentiment + matcher images, one CDK deploy
npm run deploy:matcher   # matcher only
# SKIP_CDK=1 npm run deploy:matcher
```

`infra/deploy-all.sh` builds every required image, resolves `IMAGE_DIGEST` + `MATCHER_IMAGE_DIGEST`, then deploys once.

## How to run unit suites

```bash
# Python matcher (chunker, confidence, eval, etc.)
cd packages/comment_moment_matcher && PYTHONPATH=src pytest -q

# Matcher Lambda handler
cd packages/lambdas/comment_moment_matcher
EMBEDDING_PROVIDER=fake PYTHONPATH=../../comment_moment_matcher/src:. pytest -q

# Claim/cache API
cd packages/lambdas/ycv_api && npx vitest run transcripts/claimService.test.ts

# Flutter caption fetch + claim orchestration
cd packages/frontend && flutter test test/transcript/
```

## Optional follow-ups

- `remote_providers.py`: Bedrock/OpenAI stubs behind `EmbeddingProvider`
- LLM reranker: not enabled in v1; add behind a flag after embedding-only eval
