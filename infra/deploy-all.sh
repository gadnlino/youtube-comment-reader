#!/bin/bash
set -euo pipefail

# Build & push all Docker Lambda images, resolve digests, then deploy CDK once.
# Orchestrates deploy-with-sentiment.sh + deploy-with-matcher.sh (SKIP_CDK=1).

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$REPO_ROOT"

AWS_REGION=${AWS_REGION:-us-east-1}
AWS_ACCOUNT_ID=${AWS_ACCOUNT_ID:-626536433438}
IMAGE_TAG=${IMAGE_TAG:-latest}
SENTIMENT_ECR_REPO=${SENTIMENT_ECR_REPO:-youtubecommentreaderbackend-sentiment-analysis}
MATCHER_ECR_REPO=${MATCHER_ECR_REPO:-youtubecommentreaderbackend-comment-moment-matcher}

GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${BLUE}  Full Deploy — All Lambda Images + CDK${NC}"
echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""
echo "📋 Configuration:"
echo "  AWS Region: $AWS_REGION"
echo "  AWS Account: $AWS_ACCOUNT_ID"
echo "  Image Tag: $IMAGE_TAG"
echo "  Sentiment ECR: $SENTIMENT_ECR_REPO"
echo "  Matcher ECR: $MATCHER_ECR_REPO"
echo ""

resolve_digest() {
  local repo="$1"
  local digest
  digest=$(aws ecr describe-images \
    --repository-name "$repo" \
    --region "$AWS_REGION" \
    --image-ids imageTag="$IMAGE_TAG" \
    --query 'imageDetails[0].imageDigest' \
    --output text)
  if [ -z "$digest" ] || [ "$digest" = "None" ]; then
    echo -e "${RED}❌ Failed to resolve digest for $repo:$IMAGE_TAG${NC}" >&2
    exit 1
  fi
  echo "$digest"
}

# ----------------------------------------------------------------------------
# 1) Sentiment image (build + push only)
# ----------------------------------------------------------------------------
echo -e "${BLUE}━━━ [1/3] Sentiment analysis image ━━━${NC}"
SKIP_CDK=1 AWS_REGION="$AWS_REGION" AWS_ACCOUNT_ID="$AWS_ACCOUNT_ID" IMAGE_TAG="$IMAGE_TAG" \
  bash "$SCRIPT_DIR/deploy-with-sentiment.sh"

IMAGE_DIGEST=$(resolve_digest "$SENTIMENT_ECR_REPO")
export IMAGE_DIGEST
echo -e "${GREEN}   IMAGE_DIGEST=$IMAGE_DIGEST${NC}"
echo ""

# ----------------------------------------------------------------------------
# 2) Matcher image (build + push only)
# ----------------------------------------------------------------------------
echo -e "${BLUE}━━━ [2/3] Comment moment matcher image ━━━${NC}"
SKIP_CDK=1 AWS_REGION="$AWS_REGION" AWS_ACCOUNT_ID="$AWS_ACCOUNT_ID" IMAGE_TAG="$IMAGE_TAG" \
  bash "$SCRIPT_DIR/deploy-with-matcher.sh"

MATCHER_IMAGE_DIGEST=$(resolve_digest "$MATCHER_ECR_REPO")
export MATCHER_IMAGE_DIGEST
echo -e "${GREEN}   MATCHER_IMAGE_DIGEST=$MATCHER_IMAGE_DIGEST${NC}"
echo ""

# ----------------------------------------------------------------------------
# 3) Single CDK deploy with both digests
# ----------------------------------------------------------------------------
echo -e "${BLUE}━━━ [3/3] CDK deploy (both digests) ━━━${NC}"
echo -e "${YELLOW}   IMAGE_DIGEST=$IMAGE_DIGEST${NC}"
echo -e "${YELLOW}   MATCHER_IMAGE_DIGEST=$MATCHER_IMAGE_DIGEST${NC}"
echo ""

cdk bootstrap "aws://$AWS_ACCOUNT_ID/$AWS_REGION" > /dev/null 2>&1 || true

echo -e "${YELLOW}   Synthesizing...${NC}"
cdk synth --verbose 2>&1 | grep -E "(Stack|Synthesis)" || true

echo -e "${YELLOW}   Deploying...${NC}"
cdk deploy '*' --require-approval never --verbose

echo ""
echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${GREEN}🎉 Full deployment completed successfully!${NC}"
echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""
echo "   IMAGE_DIGEST=$IMAGE_DIGEST"
echo "   MATCHER_IMAGE_DIGEST=$MATCHER_IMAGE_DIGEST"
echo ""

echo "📊 Stack Outputs:"
aws cloudformation describe-stacks \
  --stack-name YouTubeCommentReaderBackendStack \
  --region "$AWS_REGION" \
  --query 'Stacks[0].Outputs[*].[OutputKey,OutputValue]' \
  --output table || true

echo ""
echo -e "${GREEN}✨ Sentiment + comment moment matcher are ready.${NC}"
