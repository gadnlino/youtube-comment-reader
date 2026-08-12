# Infraestrutura — Deploy

Scripts de implantação do backend (Docker + ECR + AWS CDK). Substitui a antiga pasta raiz `/scripts/`.

## Propósito

Publicar as imagens Docker necessárias (sentimento + comment-moment matcher) e implantar a stack `YouTubeCommentReaderBackendStack` com os digests ECR corretos.

## Conteúdo

| Arquivo | Finalidade |
|----------|------------|
| `deploy-all.sh` | **Preferido** — build/push de todas as imagens, resolve digests, um único `cdk deploy` |
| `deploy-with-sentiment.sh` | Só sentimento → `IMAGE_DIGEST` → CDK (ou `SKIP_CDK=1`) |
| `deploy-with-matcher.sh` | Só matcher → `MATCHER_IMAGE_DIGEST` → CDK (ou `SKIP_CDK=1`) |
| `archive/build-and-push-sentiment-image.sh` | **Arquivado** — apenas build/push sentimento |

## Como usar

Na raiz do repositório:

```bash
npm install
npm run deploy:dev    # alias de deploy:all — todas as imagens + CDK
npm run deploy:all    # idem
npm run deploy:sentiment
npm run deploy:matcher
```

**Pré-requisitos:** Docker, AWS CLI; modelo TF-IDF em `packages/lambdas/sentiment_analysis/models/tfidf_logistic_model.pkl`; fontes do matcher em `packages/lambdas/comment_moment_matcher` + `packages/comment_moment_matcher`.

Variáveis opcionais: `AWS_REGION`, `AWS_ACCOUNT_ID`, `IMAGE_TAG`.  
Scripts individuais: `SKIP_CDK=1` (só build/push). Matcher: `BUILD_DIR`, `CLEANUP_BUILD_DIR=0`.

## Ver também

- [`../stacks/README.md`](../stacks/README.md) — o que o CDK cria
- [`../packages/lambdas/README.md`](../packages/lambdas/README.md) — funções implantadas
- [`../evaluation/scripts/CATALOG.md`](../evaluation/scripts/CATALOG.md) — entrada «implantacao»
