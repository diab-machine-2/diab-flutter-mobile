#!/usr/bin/env bash
# Ghi môi trường build vào lib/src/utils/const.dart.
# Dùng chung cho cả iOS (macOS runner) và Android (Linux runner).
# Usage: bash scripts/ci/apply_env.sh <dev|staging|pre-production|production|ngrok-dev|ngrok-staging|ngrok-production>
set -euo pipefail

ENVIRONMENT="${1:?Thiếu tham số environment}"
CONST_FILE="lib/src/utils/const.dart"

# sed -i khác nhau giữa GNU (Linux) và BSD (macOS)
sedi() {
  if sed --version >/dev/null 2>&1; then sed -i "$@"; else sed -i '' "$@"; fi
}

# 1. CONST_ENVIRONMENT
case "$ENVIRONMENT" in
  production|ngrok-production|pre-production) CONST_ENVIRONMENT="product" ;;
  staging|ngrok-staging)                      CONST_ENVIRONMENT="staging" ;;
  *)                                          CONST_ENVIRONMENT="dev" ;;
esac

# 2. IS_ENDPOINT
case "$ENVIRONMENT" in
  production|ngrok-production|pre-production) IS_ENDPOINT="is.diab.com.vn" ;;
  staging|ngrok-staging)                      IS_ENDPOINT="is.staging.diab.com.vn" ;;
  *)                                          IS_ENDPOINT="is.dev.diab.vn" ;;
esac

# 3. API_ENDPOINT
case "$ENVIRONMENT" in
  production)       API_ENDPOINT="api.diab.com.vn" ;;
  pre-production)   API_ENDPOINT="api.preprod.diab.com.vn" ;;
  staging)          API_ENDPOINT="api.staging.diab.com.vn" ;;
  ngrok-dev)        API_ENDPOINT="ngrok.api.dev.diab.vn" ;;
  ngrok-dev-2)      API_ENDPOINT="ngrok-2.api.dev.diab.vn" ;;
  ngrok-staging)    API_ENDPOINT="ngrok.api.staging.diab.com.vn" ;;
  ngrok-production) API_ENDPOINT="ngrok.api.diab.com.vn" ;;
  *)                API_ENDPOINT="api.dev.diab.vn" ;;
esac

echo "===== UPDATE const.dart ====="
echo "ENVIRONMENT=$ENVIRONMENT"
echo "CONST_ENVIRONMENT=$CONST_ENVIRONMENT"
echo "IS_ENDPOINT=$IS_ENDPOINT"
echo "API_ENDPOINT=$API_ENDPOINT"

# Khớp cả `_ENVIRONMENT_DEFAULT = "..."` (defaultValue của APP_ENV)
sedi "s|ENVIRONMENT_DEFAULT = \"[^\"]*\"|ENVIRONMENT_DEFAULT = \"$CONST_ENVIRONMENT\"|" "$CONST_FILE"

case "$CONST_ENVIRONMENT" in
  product)
    sedi "s|static const String DOMAIN = \"[^\"]*\"|static const String DOMAIN = \"$API_ENDPOINT\"|" "$CONST_FILE"
    sedi "s|static const String IS_DOMAIN = \"[^\"]*\"|static const String IS_DOMAIN = \"$IS_ENDPOINT\"|" "$CONST_FILE"
    ;;
  staging)
    sedi "s|static const String DOMAIN_STAGING = \"[^\"]*\"|static const String DOMAIN_STAGING = \"$API_ENDPOINT\"|" "$CONST_FILE"
    sedi "s|static const String IS_DOMAIN_STAGING = \"[^\"]*\"|static const String IS_DOMAIN_STAGING = \"$IS_ENDPOINT\"|" "$CONST_FILE"
    ;;
  dev)
    sedi "s|static const String DOMAIN_DEV = \"[^\"]*\"|static const String DOMAIN_DEV = \"$API_ENDPOINT\"|" "$CONST_FILE"
    sedi "s|static const String IS_DOMAIN_DEV = \"[^\"]*\"|static const String IS_DOMAIN_DEV = \"$IS_ENDPOINT\"|" "$CONST_FILE"
    ;;
esac

echo "--- const.dart sau khi sửa ---"
grep -nE "ENVIRONMENT_DEFAULT = \"|String (IS_)?DOMAIN(_STAGING|_DEV)? = " "$CONST_FILE"
