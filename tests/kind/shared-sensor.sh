#!/usr/bin/env bash
# The bundled sensor as a shared sensor of the instance, on a kind cluster
# (needs kind, kubectl, helm, docker and a running cluster: KIND_CLUSTER,
# default "chart-shared"; the node must allow unprivileged user namespaces,
# e.g. kernel.apparmor_restrict_unprivileged_userns=0 on Ubuntu 23.10+).
#
# 1. The platform installs with its hooks (migrations, then the
#    sensor-enrollment Job that registers the chart's single-use token).
# 2. The sensor (sensor.enrollment=instance) enrolls as a shared sensor,
#    starts in shared mode (sandbox and network confinement required, the
#    local policy loaded) and stays up: no container restart for
#    STAY_SECONDS, and the platform records it as an instance-scope sensor
#    that heartbeats (sensors.last_seen_at moves). Its job-signing pin is the
#    chart signer's own key, which the API pod's exporter published.
#    Before this chart fixed it, the sensor spent its token, then stopped
#    ("enrolled as a shared sensor of the instance; set SENSOR_SHARED_MODE=1")
#    and crash-looped.
# 3. The sensor NetworkPolicy, from a probe pod carrying the sensor's labels
#    (the policy selects by label; the sensor image has no shell), compared
#    with a control pod without them: the probe reaches the API and the
#    internet but not PostgreSQL, Redis or the Kubernetes API service, which
#    the control reaches. Only meaningful on a CNI that enforces
#    NetworkPolicy (kind's kindnet does since kind v0.24); the control
#    proves the targets are reachable at all.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
chart="${CHART:-$here/../../charts/openctem}"
cluster="${KIND_CLUSTER:-chart-shared}"
ns="${NAMESPACE:-openctem-shared}"
rel="shared"
sensor="deploy/$rel-openctem-sensor"
timeout="${TIMEOUT:-900}"
stay="${STAY_SECONDS:-120}"
fails=0
pass() { echo "ok   - $1"; }
fail() { echo "FAIL - $1"; fails=$((fails + 1)); }

kubectl config use-context "kind-$cluster" >/dev/null
kubectl create namespace "$ns" --dry-run=client -o yaml | kubectl apply -f - >/dev/null

app="$(sed -nE 's/^appVersion:[[:space:]]*"?([^"[:space:]]+)"?[[:space:]]*$/\1/p' "$chart/Chart.yaml")"
# The chart's default server image (openctem-server from OpenCTEM v0.23.0).
api_repo="$(sed -nE 's/^    repository: (ghcr\.io\/openctemio\/openctem-(server|api))[[:space:]]*$/\1/p' "$chart/values.yaml" | sed -n 1p)"
if ! docker manifest inspect "$api_repo:$app" >/dev/null 2>&1; then
  # Enrollment needs the API and its migrations: nothing to run against.
  echo "notice: $api_repo:$app is not published; the shared sensor run needs the API, skipped"
  exit 0
fi

# The host owner's local policy: public targets only, scan/validate/retest.
policy="$(mktemp)"
cat >"$policy" <<'EOF'
sensor:
  localPolicy:
    enabled: true
    policy: |
      apiVersion: openctem.io/sensor-policy/v1
      targets:
        allow_private: false
      checks:
        allow: [scan, validate, retest, refresh_content]
      allow_custom_templates: false
      allow_interactsh: false
      rate:
        max_rps: 100
        max_job_seconds: 14400
EOF
install=(upgrade --install "$rel" "$chart" -n "$ns" -f "$policy"
  --set api.appEnv=development
  --set sensor.enabled=true --set sensor.allowInsecureHTTP=true
  --set sensor.enrollment=instance
  --set sensor.sandbox.network=required
  --set sensor.content.persistence.size=1Gi
  # Never reaches this address: only its start order is checked.
  --set tenableConnector.enabled=true --set tenableConnector.apiUrl=https://openctem.example.com)
if ! docker manifest inspect "ghcr.io/openctemio/openctem-console:$app" >/dev/null 2>&1; then
  install+=(--set console.enabled=false)
fi
# No --wait: the migrations and enrollment Jobs are post-install hooks.
helm "${install[@]}" --timeout "${timeout}s" >/dev/null
pass "platform $app installed with hooks (migrations and sensor-enrollment Jobs completed)"
if kubectl -n "$ns" rollout status "deploy/$rel-openctem-api" --timeout="${timeout}s" >/dev/null; then
  pass "API ready"
else
  fail "API ready"
fi

sensor_pod() {
  kubectl -n "$ns" get pod -l app.kubernetes.io/component=sensor \
    --field-selector=status.phase!=Succeeded -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true
}
sensor_log() {
  local pod
  pod="$(sensor_pod)"
  [[ -n "$pod" ]] || return 0
  kubectl -n "$ns" logs "$pod" 2>/dev/null || true
  kubectl -n "$ns" logs "$pod" --previous 2>/dev/null || true
}
wait_log() {
  local pattern="$1" deadline=$((SECONDS + ${2:-timeout}))
  while ((SECONDS < deadline)); do
    if sensor_log | grep -E "$pattern" >/dev/null; then return 0; fi
    sleep 3
  done
  return 1
}
restarts() {
  kubectl -n "$ns" get pod "$(sensor_pod)" -o jsonpath='{.status.containerStatuses[0].restartCount}' 2>/dev/null || echo "?"
}
psql_q() {
  kubectl -n "$ns" exec "$rel-postgresql-0" -c postgresql -- sh -c \
    'PGPASSWORD="${POSTGRES_PASSWORD:-$(cat "$POSTGRES_PASSWORD_FILE" 2>/dev/null)}" psql -h 127.0.0.1 -U "${POSTGRES_USER:-postgres}" -d "${POSTGRES_DATABASE:-${POSTGRES_DB:-postgres}}" -tAc "$0"' "$1" 2>/dev/null || true
}

# 2. Enrolled as a shared sensor, in shared mode, and stays up. On its first
#    try: a sensor that presents its token before the API knows it waits 15
#    minutes (sensor v0.45.0).
if wait_log "Enrolled: shared sensor" 300; then
  pass "sensor enrolled as a shared sensor of the instance"
else
  fail "sensor enrolled as a shared sensor of the instance within 5 minutes"
fi
if sensor_log | grep "Pairing stopped" >/dev/null; then
  fail "the API knew the enrollment token on the sensor's first try"
else
  pass "the API knew the enrollment token on the sensor's first try"
fi
if sensor_log | grep "Shared mode: every job sandboxed and network-confined" >/dev/null; then
  pass "sensor runs in shared mode (sandboxed, network-confined)"
else
  fail "sensor runs in shared mode (sandboxed, network-confined)"
fi
if sensor_log | grep "SENSOR_SHARED_MODE=1" >/dev/null; then
  fail "sensor refused its identity for want of shared mode"
else
  pass "no shared-mode refusal in the sensor log"
fi
first="$(psql_q "select last_seen_at from sensors where scope = 'instance' order by created_at desc limit 1")"
r0="$(restarts)"
sleep "$stay"
r1="$(restarts)"
if [[ "$r0" == "$r1" && "$(kubectl -n "$ns" get pod "$(sensor_pod)" -o jsonpath='{.status.phase}')" == Running ]]; then
  pass "sensor stayed up ${stay}s without a restart (restarts: $r1)"
else
  fail "sensor stayed up ${stay}s without a restart (restarts: $r0 -> $r1)"
fi
last="$(psql_q "select last_seen_at from sensors where scope = 'instance' order by created_at desc limit 1")"
if [[ -n "$last" && "$last" != "$first" ]]; then
  pass "platform lists an instance-scope sensor that heartbeats ($first -> $last)"
else
  fail "platform lists an instance-scope sensor that heartbeats (before: '$first', after: '$last')"
fi

# 2b. The job-signing pin: the exporter copied the signer's public key into
#     <api>-signer-pub and the sensor verifies jobs against exactly that key
#     (its key id, SHA-256 of the raw key, is in the "Signed jobs" line).
pub="$(kubectl -n "$ns" get configmap "$rel-openctem-api-signer-pub" -o jsonpath='{.data.signer\.pub}' 2>/dev/null || true)"
if [[ "$pub" =~ ^[A-Za-z0-9+/]{43}=$ ]]; then
  pass "exporter published the signer's public key to the ConfigMap"
  kid="SHA256:$(printf '%s' "$pub" | base64 -d | sha256sum | cut -d' ' -f1)"
  if sensor_log | grep "Signed jobs: required.*$kid" >/dev/null; then
    pass "sensor requires jobs signed by the pinned signer key ($kid)"
  else
    fail "sensor requires jobs signed by the pinned signer key ($kid): $(sensor_log | grep -i 'signed jobs' | tail -2)"
  fi
else
  fail "exporter published the signer's public key to the ConfigMap (got '$pub')"
fi
if kubectl -n "$ns" logs "deploy/$rel-openctem-api" -c signer-pub-exporter 2>/dev/null | grep "published to ConfigMap" >/dev/null; then
  pass "exporter logged the publication"
else
  fail "exporter logged the publication"
fi

# 2d. The Tenable.sc connector starts after its token was registered.
connector="$(kubectl -n "$ns" get pod -l app.kubernetes.io/component=tenable-connector -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)"
if [[ -n "$connector" ]] && kubectl -n "$ns" wait --for=condition=Ready "pod/$connector" --timeout=300s >/dev/null; then
  # The Job is deleted once it succeeded; its event stays.
  registered="$(kubectl -n "$ns" get events --field-selector "involvedObject.kind=Job,involvedObject.name=$rel-openctem-api-tenable-connector-registration,reason=Completed" -o jsonpath='{.items[-1:].lastTimestamp}' 2>/dev/null || true)"
  started="$(kubectl -n "$ns" get pod "$connector" -o jsonpath='{.status.containerStatuses[0].state.running.startedAt}')"
  if [[ -n "$registered" && ! "$started" < "$registered" ]]; then
    pass "the connector started after its token was registered (registered $registered, started $started)"
  else
    fail "the connector started after its token was registered (registered '$registered', started $started)"
  fi
else
  fail "the Tenable.sc connector starts (pod '$connector')"
fi

# 3. The sensor NetworkPolicy, probe (sensor labels) against control.
check_image="public.ecr.aws/docker/library/busybox:1.37@sha256:bdf57e528e45e4433820e045b29b4597825a1c9e38353532d90a01445013f82e"
probe_pod() { # name labels(json)
  kubectl -n "$ns" delete pod "$1" --ignore-not-found --wait >/dev/null
  kubectl -n "$ns" run "$1" --image="$check_image" --restart=Never --labels="$2" \
    --overrides='{"spec":{"automountServiceAccountToken":false,"securityContext":{"runAsNonRoot":true,"runAsUser":999,"seccompProfile":{"type":"RuntimeDefault"}},"containers":[{"name":"'"$1"'","image":"'"$check_image"'","command":["sleep","600"],"securityContext":{"allowPrivilegeEscalation":false,"capabilities":{"drop":["ALL"]}}}]}}' >/dev/null
  kubectl -n "$ns" wait --for=condition=Ready "pod/$1" --timeout=120s >/dev/null
}
can() { # pod host port
  kubectl -n "$ns" exec "$1" -- nc -z -w 4 "$2" "$3" </dev/null >/dev/null 2>&1
}
# 2c. The bundled PostgreSQL has enough memory for the install: killed once in
#     the middle of the enrollment, it cost the sensor its single-use token.
pg="$rel-postgresql-0"
pg_restarts="$(kubectl -n "$ns" get pod "$pg" -o jsonpath='{.status.containerStatuses[0].restartCount}' 2>/dev/null || echo "?")"
peak="$(kubectl -n "$ns" exec "$pg" -c postgresql -- cat /sys/fs/cgroup/memory.peak 2>/dev/null || true)"
[[ "$peak" =~ ^[0-9]+$ ]] && echo "info - PostgreSQL used at most $((peak / 1048576))Mi of memory"
if [[ "$pg_restarts" == 0 ]]; then
  pass "the bundled PostgreSQL did not restart"
else
  fail "the bundled PostgreSQL did not restart (restarts: $pg_restarts, last end: $(kubectl -n "$ns" get pod "$pg" -o jsonpath='{.status.containerStatuses[0].lastState.terminated.reason}' 2>/dev/null))"
fi

probe_pod np-probe "app.kubernetes.io/name=openctem,app.kubernetes.io/instance=$rel,app.kubernetes.io/component=sensor"
probe_pod np-control "app.kubernetes.io/name=np-control"
api_svc="$rel-openctem-api"
for t in "PostgreSQL $rel-postgresql 5432" "Redis $rel-redis-master 6379" "Kubernetes-API kubernetes.default.svc 443"; do
  read -r what host port <<<"$t"
  if can np-control "$host" "$port"; then
    if can np-probe "$host" "$port"; then
      fail "sensor pods cannot reach $what ($host:$port)"
    else
      pass "sensor pods cannot reach $what; the control pod can"
    fi
  else
    fail "control pod reaches $what ($host:$port), so the check means something"
  fi
done
api_port="$(kubectl -n "$ns" get svc "$api_svc" -o jsonpath='{.spec.ports[?(@.name=="http")].port}')"
if can np-probe "$api_svc" "${api_port:-80}"; then
  pass "sensor pods reach the API"
else
  fail "sensor pods reach the API"
fi
if can np-probe github.com 443; then
  pass "sensor pods reach the internet (DNS and github.com:443)"
else
  fail "sensor pods reach the internet (DNS and github.com:443)"
fi
kubectl -n "$ns" delete pod np-probe np-control --wait=false >/dev/null

if [[ $fails -gt 0 ]]; then
  echo "$fails failed"
  kubectl -n "$ns" get pods -o wide || true
  sensor_log | tail -n 60 || true
  exit 1
fi
echo "all shared sensor checks passed"
