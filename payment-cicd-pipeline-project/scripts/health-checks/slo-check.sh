#!/usr/bin/env bash
# ============================================================
#  SLO Validation Script
#  Checks p95/p99 latency and error rate from Prometheus
#  Author: Venkatesh Nagelli | HCL Technologies
#  Usage : bash slo-check.sh --env prod --latency-p95-ms 200 \
#                            --latency-p99-ms 500 \
#                            --error-rate-pct 0.1 \
#                            --window-minutes 10
# ============================================================

set -euo pipefail

# ── Defaults ─────────────────────────────────────────────────
ENV="prod"
LATENCY_P95_MS=200
LATENCY_P99_MS=500
ERROR_RATE_PCT=0.1
WINDOW_MINUTES=10
PROMETHEUS_URL="${PROMETHEUS_URL:-http://prometheus.monitoring:9090}"
MAX_RETRIES=3
RETRY_DELAY=30

# ── Colour helpers ────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; NC='\033[0m'
pass() { echo -e "${GREEN}✅ PASS${NC} $*"; }
fail() { echo -e "${RED}❌ FAIL${NC} $*"; }
info() { echo -e "${YELLOW}ℹ️  INFO${NC} $*"; }

# ── Argument parsing ─────────────────────────────────────────
while [[ $# -gt 0 ]]; do
  case $1 in
    --env)               ENV="$2";              shift 2 ;;
    --latency-p95-ms)    LATENCY_P95_MS="$2";   shift 2 ;;
    --latency-p99-ms)    LATENCY_P99_MS="$2";   shift 2 ;;
    --error-rate-pct)    ERROR_RATE_PCT="$2";   shift 2 ;;
    --window-minutes)    WINDOW_MINUTES="$2";   shift 2 ;;
    --prometheus-url)    PROMETHEUS_URL="$2";   shift 2 ;;
    *) echo "Unknown flag: $1"; exit 1 ;;
  esac
done

NAMESPACE="payments-${ENV}"
WINDOW="${WINDOW_MINUTES}m"

echo ""
echo "══════════════════════════════════════════════"
echo "  SLO Validation — Environment: ${ENV}"
echo "  Window: ${WINDOW} | Prometheus: ${PROMETHEUS_URL}"
echo "══════════════════════════════════════════════"

# ── Prometheus query helper ───────────────────────────────────
query_prometheus() {
  local query="$1"
  local encoded
  encoded=$(python3 -c "import urllib.parse; print(urllib.parse.quote('${query}'))")
  
  local result
  result=$(curl -sf \
    "${PROMETHEUS_URL}/api/v1/query?query=${encoded}" \
    --max-time 10 \
    | python3 -c "
import sys, json
data = json.load(sys.stdin)
results = data.get('data', {}).get('result', [])
if results:
    print(results[0]['value'][1])
else:
    print('NaN')
")
  echo "${result}"
}

# ── Check 1: p95 Latency ─────────────────────────────────────
info "Checking p95 latency (threshold: < ${LATENCY_P95_MS}ms) ..."
P95_QUERY="histogram_quantile(0.95, sum(rate(http_server_requests_seconds_bucket{namespace=\"${NAMESPACE}\", status!~\"5..\"}[${WINDOW}])) by (le)) * 1000"

P95_VALUE=$(query_prometheus "${P95_QUERY}")

if [[ "${P95_VALUE}" == "NaN" || -z "${P95_VALUE}" ]]; then
  info "No p95 data yet — skipping (metric may not exist in ${ENV})"
else
  P95_INT=$(printf "%.0f" "${P95_VALUE}")
  if (( P95_INT < LATENCY_P95_MS )); then
    pass "p95 latency: ${P95_INT}ms < ${LATENCY_P95_MS}ms threshold"
  else
    fail "p95 latency: ${P95_INT}ms EXCEEDS ${LATENCY_P95_MS}ms threshold"
    SLO_FAILED=1
  fi
fi

# ── Check 2: p99 Latency ─────────────────────────────────────
info "Checking p99 latency (threshold: < ${LATENCY_P99_MS}ms) ..."
P99_QUERY="histogram_quantile(0.99, sum(rate(http_server_requests_seconds_bucket{namespace=\"${NAMESPACE}\"}[${WINDOW}])) by (le)) * 1000"

P99_VALUE=$(query_prometheus "${P99_QUERY}")

if [[ "${P99_VALUE}" == "NaN" || -z "${P99_VALUE}" ]]; then
  info "No p99 data yet — skipping"
else
  P99_INT=$(printf "%.0f" "${P99_VALUE}")
  if (( P99_INT < LATENCY_P99_MS )); then
    pass "p99 latency: ${P99_INT}ms < ${LATENCY_P99_MS}ms threshold"
  else
    fail "p99 latency: ${P99_INT}ms EXCEEDS ${LATENCY_P99_MS}ms threshold"
    SLO_FAILED=1
  fi
fi

# ── Check 3: Error Rate ───────────────────────────────────────
info "Checking error rate (threshold: < ${ERROR_RATE_PCT}%) ..."
ERR_QUERY="sum(rate(http_server_requests_seconds_count{namespace=\"${NAMESPACE}\", status=~\"5..\"}[${WINDOW}])) / sum(rate(http_server_requests_seconds_count{namespace=\"${NAMESPACE}\"}[${WINDOW}])) * 100"

ERR_VALUE=$(query_prometheus "${ERR_QUERY}")

if [[ "${ERR_VALUE}" == "NaN" || -z "${ERR_VALUE}" ]]; then
  pass "Error rate: 0% (no 5xx responses — excellent)"
else
  # Compare floats
  PASS=$(python3 -c "print('yes' if float('${ERR_VALUE}') < float('${ERROR_RATE_PCT}') else 'no')")
  if [[ "${PASS}" == "yes" ]]; then
    pass "Error rate: ${ERR_VALUE}% < ${ERROR_RATE_PCT}% threshold"
  else
    fail "Error rate: ${ERR_VALUE}% EXCEEDS ${ERROR_RATE_PCT}% threshold"
    SLO_FAILED=1
  fi
fi

# ── Check 4: Pod readiness ────────────────────────────────────
info "Checking pod readiness in namespace ${NAMESPACE} ..."
TOTAL=$(kubectl get pods -n "${NAMESPACE}" -l app.kubernetes.io/name=payment-service --no-headers 2>/dev/null | wc -l)
READY=$(kubectl get pods -n "${NAMESPACE}" -l app.kubernetes.io/name=payment-service --no-headers 2>/dev/null | grep -c "Running" || true)

if [[ "${READY}" -eq "${TOTAL}" && "${TOTAL}" -gt 0 ]]; then
  pass "All ${READY}/${TOTAL} pods are Running"
else
  fail "Only ${READY}/${TOTAL} pods are Running"
  SLO_FAILED=1
fi

# ── Result ────────────────────────────────────────────────────
echo ""
echo "══════════════════════════════════════════════"
if [[ "${SLO_FAILED:-0}" -eq 1 ]]; then
  echo -e "${RED}  ❌ SLO VALIDATION FAILED — rollback recommended${NC}"
  echo "══════════════════════════════════════════════"
  exit 1
else
  echo -e "${GREEN}  ✅ ALL SLOs PASSED — deployment is healthy${NC}"
  echo "══════════════════════════════════════════════"
  exit 0
fi
