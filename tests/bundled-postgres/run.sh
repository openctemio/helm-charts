#!/usr/bin/env bash
# The memory of the bundled PostgreSQL (postgresql.primary.*), rendered with
# `helm template`: the chart's default, and that a user's own values win.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
chart="${CHART:-$here/../../charts/openctem}"
fails=0
pass() { echo "ok   - $1"; }
fail() { echo "FAIL - $1"; fails=$((fails + 1)); }

# The resources of the PostgreSQL container as one line of JSON, or "none"
# when no bundled PostgreSQL is rendered.
resources() {
  helm template t "$chart" --set api.appEnv=development "$@" | python3 -c '
import json, sys, yaml
for d in yaml.safe_load_all(sys.stdin):
    if d and d["kind"] == "StatefulSet" and d["metadata"]["name"] == "t-postgresql":
        c = next(c for c in d["spec"]["template"]["spec"]["containers"] if c["name"] == "postgresql")
        r = c.get("resources") or {}
        for k in r.values():
            k.pop("ephemeral-storage", None)
        print(json.dumps(r, sort_keys=True, separators=(",", ":")))
        break
else:
    print("none")'
}
expect() { # name want args...
  local name="$1" want="$2" got
  shift 2
  got="$(resources "$@")"
  if [[ "$got" == "$want" ]]; then pass "$name"; else fail "$name: got $got, want $want"; fi
}

expect "default: 1Gi, at most 1536Mi" \
  '{"limits":{"cpu":"750m","memory":"1536Mi"},"requests":{"cpu":"500m","memory":"1024Mi"}}'
expect "a user's own resources are used as they are" \
  '{"limits":{"memory":"2Gi"},"requests":{"memory":"1Gi"}}' \
  --set postgresql.primary.resources.requests.memory=1Gi --set postgresql.primary.resources.limits.memory=2Gi
expect "own resources smaller than the default stay as they are" \
  '{"limits":{"memory":"256Mi"}}' --set postgresql.primary.resources.limits.memory=256Mi
expect "a user's own preset wins" \
  '{"limits":{"cpu":"150m","memory":"192Mi"},"requests":{"cpu":"100m","memory":"128Mi"}}' \
  --set postgresql.primary.resourcesPreset=nano
expect "preset none sets no limits" '{}' --set postgresql.primary.resourcesPreset=none
expect "an external database renders no bundled PostgreSQL" none \
  --set postgresql.enabled=false --set database.host=db.example.com --set database.auth.existingSecret=db

if [[ $fails -gt 0 ]]; then
  echo "$fails failed"
  exit 1
fi
echo "all bundled PostgreSQL checks passed"
