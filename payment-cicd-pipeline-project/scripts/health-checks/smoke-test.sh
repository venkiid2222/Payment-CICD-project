#!/usr/bin/env bash
# ============================================================
#  Smoke Test Script — Payment Service
#  Runs after every deployment to validate basic service health
#  Author: Venkatesh Nagelli | HCL Technologies
#  Usage : bash smoke-test.sh <env>
# ============================================================

set -euo pipefail

ENV="${1:-dev}"
MAX_RETRIES=10
RETRY_DELAY=15

BASE_URLS=(
  dev="https://payment-dev.hcl-internal.com"
  qa="https://payment-qa.hcl-internal.com"
  uat="https://payment-uat.hcl-internal.com"
  prod="https://payment.hcl-internal.com"
)

# Build associative array
declare -A URL_MAP
for pair in "${BASE_URLS[@]}"; do
  URL_MAP["${pair%%=*}"]="${pair##*=}"
done

BASE_URL="${URL_MAP[$ENV]}"

GREEN='\033[0;32m'; RED='\033[0;31m'; YELLOW='\033[1;33m'; NC='\033[0m'

echo ""
echo "🔍 Running smoke tests against ${ENV}: ${BASE_URL}"
echo "────────────────────────────────────────────────"

# ── Helper: HTTP check ────────────────────────────────────────
check_endpoint() {
  local description="$1"
  local url="$2"
  local expected_status="${3:-200}"
  local expected_body="${4:-}"

  for i in $(seq 1 "${MAX_RETRIES}"); do
    HTTP_STATUS=$(curl -sf -o /tmp/smoke_response.json \
      -w "%{http_code}" \
      --max-time 10 \
      "${url}" 2>/dev/null || echo "000")

    if [[ "${HTTP_STATUS}" == "${expected_status}" ]]; then
      if [[ -n "${expected_body}" ]]; then
        if grep -q "${expected_body}" /tmp/smoke_response.json 2>/dev/null; then
          echo -e "${GREEN}✅ PASS${NC} [${HTTP_STATUS}] ${description}"
          return 0
        fi
      else
        echo -e "${GREEN}✅ PASS${NC} [${HTTP_STATUS}] ${description}"
        return 0
      fi
    fi

    echo -e "${YELLOW}⏳ RETRY ${i}/${MAX_RETRIES}${NC} [${HTTP_STATUS}] ${description} — waiting ${RETRY_DELAY}s"
    sleep "${RETRY_DELAY}"
  done

  echo -e "${RED}❌ FAIL${NC} [${HTTP_STATUS}] ${description} after ${MAX_RETRIES} retries"
  return 1
}

FAILED=0

# ── Test 1: Liveness ─────────────────────────────────────────
check_endpoint \
  "Liveness probe" \
  "${BASE_URL}/actuator/health/liveness" \
  "200" \
  '"status":"UP"' || FAILED=1

# ── Test 2: Readiness ────────────────────────────────────────
check_endpoint \
  "Readiness probe" \
  "${BASE_URL}/actuator/health/readiness" \
  "200" \
  '"status":"UP"' || FAILED=1

# ── Test 3: API Info ─────────────────────────────────────────
check_endpoint \
  "Application info endpoint" \
  "${BASE_URL}/actuator/info" \
  "200" || FAILED=1

# ── Test 4: Payment API health ───────────────────────────────
check_endpoint \
  "Payment API /v1/health" \
  "${BASE_URL}/api/v1/health" \
  "200" \
  '"service":"payment-service"' || FAILED=1

# ── Test 5: Metrics endpoint ─────────────────────────────────
check_endpoint \
  "Prometheus metrics endpoint" \
  "${BASE_URL}/actuator/prometheus" \
  "200" \
  "jvm_memory_used_bytes" || FAILED=1

# ── Test 6: Payment status API (read-only) ───────────────────
check_endpoint \
  "Payment status API (GET)" \
  "${BASE_URL}/api/v1/payments/status?txnId=smoke-test-001" \
  "404" || FAILED=1  # 404 is expected — txn doesn't exist, proves routing works

echo ""
echo "────────────────────────────────────────────────"
if [[ "${FAILED}" -eq 1 ]]; then
  echo -e "${RED}❌ SMOKE TESTS FAILED on ${ENV}${NC}"
  exit 1
else
  echo -e "${GREEN}✅ ALL SMOKE TESTS PASSED on ${ENV}${NC}"
  exit 0
fi
