#!/bin/bash
set -euo pipefail

# Sibling of deploy-with-sentiment.sh for the comment moment matcher Lambda.
# Builds the Docker image (with monorepo library staged into the build context),
# pushes to ECR, exports MATCHER_IMAGE_DIGEST, and deploys CDK stacks.

echo "🚀 Starting comment moment matcher deployment..."
echo ""

# Move to repo root (script lives in infra/)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$REPO_ROOT"

# Configuration
AWS_REGION=${AWS_REGION:-us-east-1}
AWS_ACCOUNT_ID=${AWS_ACCOUNT_ID:-626536433438}
ECR_REPO_NAME="youtubecommentreaderbackend-comment-moment-matcher"
IMAGE_TAG=${IMAGE_TAG:-latest}
LAMBDA_DIR="packages/lambdas/comment_moment_matcher"
LIB_SRC="packages/comment_moment_matcher/src/comment_moment_matcher"
SKIP_CDK=${SKIP_CDK:-0}
BUILD_DIR="${BUILD_DIR:-$(mktemp -d "${TMPDIR:-/tmp}/cmm-build.XXXXXX")}"
CLEANUP_BUILD_DIR=${CLEANUP_BUILD_DIR:-1}

# Colors
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${BLUE}  Comment Moment Matcher — Build, Push, Deploy${NC}"
echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""
echo "📋 Configuration:"
echo "  AWS Region: $AWS_REGION"
echo "  AWS Account: $AWS_ACCOUNT_ID"
echo "  ECR Repository: $ECR_REPO_NAME"
echo "  Image Tag: $IMAGE_TAG"
echo "  Build Dir: $BUILD_DIR"
echo "  Skip CDK: $SKIP_CDK"
echo ""

cleanup() {
  if [ "$CLEANUP_BUILD_DIR" = "1" ] && [ -d "$BUILD_DIR" ]; then
    rm -rf "$BUILD_DIR"
  fi
}
trap cleanup EXIT

# ============================================================================
# STEP 1: Prerequisites
# ============================================================================
echo -e "${BLUE}━━━ Step 1/7: Checking Prerequisites ━━━${NC}"

if ! docker info > /dev/null 2>&1; then
  echo -e "${RED}❌ Docker is not running. Please start Docker Desktop.${NC}"
  exit 1
fi
echo -e "${GREEN}   ✅ Docker is running${NC}"

if ! aws sts get-caller-identity > /dev/null 2>&1; then
  echo -e "${RED}❌ AWS CLI is not configured. Run 'aws configure' first.${NC}"
  exit 1
fi
echo -e "${GREEN}   ✅ AWS CLI is configured${NC}"

if [ ! -f "$LAMBDA_DIR/handler.py" ] || [ ! -f "$LAMBDA_DIR/Dockerfile" ]; then
  echo -e "${RED}❌ Matcher Lambda sources missing under $LAMBDA_DIR${NC}"
  exit 1
fi
echo -e "${GREEN}   ✅ Matcher Lambda sources present${NC}"

if [ ! -d "$LIB_SRC" ]; then
  echo -e "${RED}❌ Matcher library missing: $LIB_SRC${NC}"
  exit 1
fi
echo -e "${GREEN}   ✅ Matcher library present${NC}"
echo ""

# ============================================================================
# STEP 2: Stage Docker build context
# ============================================================================
echo -e "${BLUE}━━━ Step 2/7: Staging Docker Build Context ━━━${NC}"

mkdir -p "$BUILD_DIR/comment_moment_matcher_src"
cp -R "$LIB_SRC" "$BUILD_DIR/comment_moment_matcher_src/comment_moment_matcher"
cp "$LAMBDA_DIR/handler.py" "$LAMBDA_DIR/requirements.txt" "$LAMBDA_DIR/Dockerfile" "$BUILD_DIR/"

echo -e "${GREEN}   ✅ Build context ready${NC}"
echo ""

# ============================================================================
# STEP 3: ECR repository
# ============================================================================
echo -e "${BLUE}━━━ Step 3/7: Preparing ECR Repository ━━━${NC}"

if ! aws ecr describe-repositories --repository-names "$ECR_REPO_NAME" --region "$AWS_REGION" > /dev/null 2>&1; then
  echo -e "${YELLOW}   Repository doesn't exist. Creating...${NC}"
  aws ecr create-repository \
    --repository-name "$ECR_REPO_NAME" \
    --region "$AWS_REGION" \
    --image-scanning-configuration scanOnPush=true \
    > /dev/null
  echo -e "${GREEN}   ✅ Repository created${NC}"
else
  echo -e "${GREEN}   ✅ Repository exists${NC}"
fi
echo ""

# ============================================================================
# STEP 4: Login to ECR
# ============================================================================
echo -e "${BLUE}━━━ Step 4/7: Authenticating with ECR ━━━${NC}"

aws ecr get-login-password --region "$AWS_REGION" | \
  docker login --username AWS --password-stdin "$AWS_ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com" > /dev/null 2>&1

echo -e "${GREEN}   ✅ Authenticated with ECR${NC}"
echo ""

# ============================================================================
# STEP 5: Build
# ============================================================================
echo -e "${BLUE}━━━ Step 5/7: Building Docker Image ━━━${NC}"
echo -e "${YELLOW}   This may take several minutes (sentence-transformers deps)...${NC}"

docker build \
  --platform linux/amd64 \
  --no-cache \
  -t "$ECR_REPO_NAME:$IMAGE_TAG" \
  "$BUILD_DIR" \
  2>&1 | grep -E "(Step|Successfully built|writing image|DONE)" || true

echo -e "${GREEN}   ✅ Image built successfully${NC}"
echo ""

# ============================================================================
# STEP 6: Push + resolve digest
# ============================================================================
echo -e "${BLUE}━━━ Step 6/7: Pushing Image to ECR ━━━${NC}"

ECR_IMAGE_URI="$AWS_ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com/$ECR_REPO_NAME:$IMAGE_TAG"

docker tag "$ECR_REPO_NAME:$IMAGE_TAG" "$ECR_IMAGE_URI"
docker push "$ECR_IMAGE_URI" 2>&1 | grep -E "(Pushing|Pushed|digest:)" || true

MATCHER_IMAGE_DIGEST=$(aws ecr describe-images \
  --repository-name "$ECR_REPO_NAME" \
  --region "$AWS_REGION" \
  --image-ids imageTag="$IMAGE_TAG" \
  --query 'imageDetails[0].imageDigest' \
  --output text)

if [ -z "$MATCHER_IMAGE_DIGEST" ] || [ "$MATCHER_IMAGE_DIGEST" = "None" ]; then
  echo -e "${RED}❌ Failed to resolve image digest from ECR${NC}"
  exit 1
fi

echo -e "${GREEN}   ✅ Image pushed successfully${NC}"
echo "   📦 Image URI: $ECR_IMAGE_URI"
echo "   🔑 Digest: $MATCHER_IMAGE_DIGEST"
echo ""

export MATCHER_IMAGE_DIGEST

# ============================================================================
# STEP 7: CDK deploy (optional)
# ============================================================================
if [ "$SKIP_CDK" = "1" ]; then
  echo -e "${YELLOW}━━━ Step 7/7: Skipping CDK (SKIP_CDK=1) ━━━${NC}"
  echo "   Export for later deploy:"
  echo "   export MATCHER_IMAGE_DIGEST=$MATCHER_IMAGE_DIGEST"
  echo ""
  echo -e "${GREEN}✨ Matcher image ready. Run cdk deploy with MATCHER_IMAGE_DIGEST set.${NC}"
  exit 0
fi

echo -e "${BLUE}━━━ Step 7/7: Deploying CDK Stack ━━━${NC}"
echo -e "${YELLOW}   Using MATCHER_IMAGE_DIGEST: $MATCHER_IMAGE_DIGEST${NC}"

cdk bootstrap "aws://$AWS_ACCOUNT_ID/$AWS_REGION" > /dev/null 2>&1 || true

echo -e "${YELLOW}   Synthesizing CloudFormation templates...${NC}"
cdk synth --verbose 2>&1 | grep -E "(Stack|Synthesis)" || true

echo -e "${YELLOW}   Deploying to AWS...${NC}"
cdk deploy '*' --require-approval never --verbose

echo ""
echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${GREEN}🎉 Matcher deployment completed successfully!${NC}"
echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""

echo "📊 Stack Outputs (matcher-related):"
aws cloudformation describe-stacks \
  --stack-name YouTubeCommentReaderBackendStack \
  --region "$AWS_REGION" \
  --query 'Stacks[0].Outputs[?contains(OutputKey, `CommentMoment`) || contains(OutputKey, `Matcher`)].[OutputKey,OutputValue]' \
  --output table || true

echo ""
echo -e "${GREEN}✨ Comment moment matcher Lambda is ready to use!${NC}"
echo "   Digest used: $MATCHER_IMAGE_DIGEST"
