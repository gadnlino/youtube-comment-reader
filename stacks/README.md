# Stacks — AWS CDK

Definição da infraestrutura cloud do backend.

## Propósito

Stack CDK que provisiona API Gateway, DynamoDB (cache), Lambdas TypeScript (`ycv_api`), Lambda Python de sentimento (imagem ECR) e warmup.

## Conteúdo

| Arquivo | Finalidade |
|----------|------------|
| `YouTubeCommentReaderBackendStack.ts` | Stack principal (recursos e outputs) |
| `../cdk.ts` | Entrada CDK (`ENV_NAME`, conta/região) |

A Lambda de sentimento usa `IMAGE_DIGEST`; a de moment matching usa `MATCHER_IMAGE_DIGEST` (ambas via env no deploy ou fallback em código).

## Como usar

```bash
npm run deploy:dev       # all images + CDK → infra/deploy-all.sh
npm run deploy:all       # idem
npm run deploy:sentiment # sentiment only
npm run deploy:matcher   # matcher only
```

Sintetizar sem deploy: `npx cdk synth` (na raiz).

## Ver também

- [`../infra/README.md`](../infra/README.md) — deploy
- [`../packages/lambdas/README.md`](../packages/lambdas/README.md) — código das funções
