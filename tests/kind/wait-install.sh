#!/usr/bin/env bash
# `helm install --wait` on a kind cluster (needs kind, kubectl, helm, docker and
# a running cluster: KIND_CLUSTER, default "chart-smoke"; run after run.sh).
#
# With the migrations not a hook (api.migrations.hooks.enabled=false) a first
# install may use --wait. Helm then runs the post-install hooks only once every
# pod is ready, so no pod may wait for a hook without end: the Tenable.sc
# connector, which waits for the registration of its token, must go on.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
chart="${CHART:-$here/../../charts/openctem}"
cluster="${KIND_CLUSTER:-chart-smoke}"
ns="${NAMESPACE:-openctem-wait}"
rel="waited"
fails=0
pass() { echo "ok   - $1"; }
fail() { echo "FAIL - $1"; fails=$((fails + 1)); }

kubectl config use-context "kind-$cluster" >/dev/null
app="$(sed -nE 's/^appVersion:[[:space:]]*"?([^"[:space:]]+)"?[[:space:]]*$/\1/p' "$chart/Chart.yaml")"
api_repo="$(sed -nE 's/^    repository: (ghcr\.io\/openctemio\/openctem-(server|api))[[:space:]]*$/\1/p' "$chart/values.yaml" | sed -n 1p)"
if ! docker manifest inspect "$api_repo:$app" >/dev/null 2>&1; then
  echo "notice: $api_repo:$app is not published; the --wait install needs the API, skipped"
  exit 0
fi
# Make room: the smoke release is no longer needed.
kubectl delete namespace openctem-smoke --ignore-not-found --wait=false >/dev/null

if helm install "$rel" "$chart" -n "$ns" --create-namespace --wait --timeout 10m \
  --set api.appEnv=development --set api.migrations.hooks.enabled=false \
  --set tenableConnector.enabled=true --set tenableConnector.apiUrl=https://openctem.example.com >/dev/null; then
  pass "helm install --wait finished in ${SECONDS}s"
else
  fail "helm install --wait finished (after ${SECONDS}s)"
fi
connector="$(kubectl -n "$ns" get pod -l app.kubernetes.io/component=tenable-connector -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)"
if kubectl -n "$ns" logs "$connector" -c wait-for-registration 2>/dev/null | grep "starts anyway" >/dev/null; then
  pass "the connector stopped waiting for the hook and started"
else
  fail "the connector stopped waiting for the hook and started (pod '$connector')"
fi
if kubectl -n "$ns" get configmap "$rel-openctem-tenable-connector-registered" >/dev/null 2>&1; then
  pass "the hooks ran after the wait"
else
  fail "the hooks ran after the wait"
fi

if [[ $fails -gt 0 ]]; then
  echo "$fails failed"
  kubectl -n "$ns" get pods -o wide || true
  exit 1
fi
echo "all --wait install checks passed"
