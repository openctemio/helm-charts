#!/usr/bin/env bash
# Schema checks: render the chart with representative values and validate
# every manifest against the Kubernetes API schemas (kubeconform, strict:
# unknown fields fail). CRDs without a published schema (ServiceMonitor,
# PrometheusRule, HTTPRoute) are skipped.
# Usage: tests/kubeconform/run.sh  (needs helm, kubeconform; dependencies built)
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
chart="${CHART:-$here/../../charts/openctem}"
k8s="${KUBERNETES_VERSION:-1.34.0}"
fails=0

check() { # name helm-args...
  local name="$1"; shift
  if helm template t "$chart" "$@" | kubeconform -strict -summary -kubernetes-version "$k8s" -ignore-missing-schemas; then
    echo "ok   - $name"
  else
    echo "FAIL - $name"; fails=$((fails + 1))
  fi
}

check "dev/eval defaults" --set api.appEnv=development
check "Tenable.sc connector (Secret, Job, Deployment, claim, NetworkPolicy)" --set api.appEnv=development --set tenableConnector.enabled=true --set tenableConnector.apiUrl=https://openctem.example.com --set 'tenableConnector.denyRanges={10.42.0.0/16}'
check "sensor (pairing)" --set api.appEnv=development --set sensor.enabled=true --set sensor.allowInsecureHTTP=true
check "sensor (API key, local policy, outbox volume), NetworkPolicy, monitoring" \
  --set api.appEnv=development --set sensor.enabled=true --set sensor.allowInsecureHTTP=true --set sensor.apiKey=octs_test \
  --set sensor.localPolicy.enabled=true --set sensor.outbox.persistence.enabled=true \
  --set networkPolicy.enabled=true --set monitoring.enabled=true \
  --set monitoring.serviceMonitor.enabled=true --set monitoring.token=0123456789abcdef0123456789abcdef
check "sensor with its own seccomp profile (installer DaemonSet)" --set api.appEnv=development --set sensor.enabled=true --set sensor.allowInsecureHTTP=true \
  --set sensor.sandbox.seccompProfile=openctem --set sensor.sandbox.network=required
check "bundled shared sensor (instance), sensor NetworkPolicy" --set api.appEnv=development --set sensor.enabled=true --set sensor.allowInsecureHTTP=true \
  --set sensor.enrollment=instance --set sensor.sandbox.network=required --set sensor.localPolicy.enabled=true
check "sensor pinned to an offline job-signing root" --set api.appEnv=development --set sensor.enabled=true --set sensor.allowInsecureHTTP=true \
  --set "sensor.jobSigning.root=SHA256:$(printf 'a%.0s' {1..64})" --set api.signer.keyset.existingSecret=ks
check "gateway caddy" --set api.appEnv=development --set gateway.mode=caddy --set gateway.host=openctem.example.com --set "gateway.trustedProxies={10.244.0.0/16}"
check "gateway caddy, sensor gRPC by ALPN (layer4 image), NetworkPolicy" --set api.appEnv=development --set gateway.mode=caddy \
  --set gateway.host=openctem.example.com --set "gateway.trustedProxies={10.244.0.0/16}" --set gateway.caddy.image.layer4=true \
  --set networkPolicy.enabled=true
check "gateway caddy, dedicated sensor host (passthrough)" --set api.appEnv=development --set gateway.mode=caddy \
  --set gateway.host=openctem.example.com --set "gateway.trustedProxies={10.244.0.0/16}" --set gateway.caddy.image.layer4=true \
  --set gateway.caddy.sensorGateway=passthrough --set api.sensorTransport.publicHost=sensors.example.com:443
check "sensor gRPC on a dedicated Service, NetworkPolicy" --set api.appEnv=development \
  --set api.sensorTransport.publicHost=sensors.example.com:443 --set api.sensorTransport.dedicatedService.enabled=true \
  --set networkPolicy.enabled=true
check "sensor protocol v3 off" --set api.appEnv=development --set api.sensorTransport.mode=off
check "off-cluster backup CronJob" --set api.appEnv=development --set backup.enabled=true --set backup.rclone.existingSecret=offsite
check "production values" -f "$chart/values-production.yaml"
check "production values, generated signer key" -f "$chart/values-production.yaml" --set api.signer.key.existingSecret= --set api.signer.key.generate=true
for size in small medium large; do
  check "production values + $size preset" -f "$chart/values-production.yaml" -f "$chart/values-$size.yaml"
done

if [[ $fails -gt 0 ]]; then echo "$fails failed"; exit 1; fi
echo "all kubeconform checks passed"
