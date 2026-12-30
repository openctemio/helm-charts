#!/usr/bin/env bash
# Render checks for the bundled Tenable.sc connector (tenableConnector.*):
# off by default; on, it renders the token Secret, the registration Job, the
# hardened Deployment and the NetworkPolicy; the Deployment holds no database
# or API secret; the policy never lists a datastore.
# Usage: tests/tenable-connector/run.sh  (needs helm; dependencies built)
# shellcheck disable=SC2015 # pass() never fails, so "a && pass || fail" is if/else here
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
chart="${CHART:-$here/../../charts/openctem}"
fails=0

pass() { echo "ok   - $1"; }
fail() { echo "FAIL - $1"; fails=$((fails + 1)); }

on=(--set tenableConnector.enabled=true --set tenableConnector.apiUrl=https://openctem.example.com
    --set 'tenableConnector.denyRanges={10.42.0.0/16,10.43.0.0/16}')
render() { helm template t "$chart" --set api.appEnv=development "$@" 2>&1; }
expect() { if grep -qF -- "$2" <<<"$3"; then pass "$1"; else fail "$1 (missing: $2)"; fi; }
reject() { if grep -qF -- "$2" <<<"$3"; then fail "$1 (unexpected: $2)"; else pass "$1"; fi; }
must_fail() { # description, message, helm args
  local d="$1" m="$2" out; shift 2
  if out="$(render "$@")"; then fail "$d (render succeeded)"; else expect "$d" "$m" "$out"; fi
}

# 1. Off by default: nothing rendered.
out="$(render)"
reject "default: no connector" "tenable-connector" "$out"
reject "default: no registration" "connector-token" "$out"

# 2. On: Secret, Job, Deployment, NetworkPolicy, claim.
out="$(render "${on[@]}")"
expect "Secret" "name: t-openctem-tenable-connector-enrollment" "$out"
if grep -Eq '^  token: "octe_[0-9A-Za-z]{49}"$' <<<"$out"; then pass "token is octe_ + 49 letters or digits"; else fail "token shape"; fi
expect "Secret exists before the upgrade Job" '"helm.sh/hook": pre-install,pre-upgrade' "$out"
job="$(render "${on[@]}" -s templates/tenable-connector-registration.yaml)"
expect "Job: runs after install and before upgrade" '"helm.sh/hook": post-install,pre-upgrade' "$job"
expect "Job: after the bootstrap Job and the migrations" '"helm.sh/hook-weight": "6"' "$job"
expect "Job: removed once it succeeded" "before-hook-creation,hook-succeeded" "$job"
for a in '- "connector-token"' '- "-if-missing"' '- "-optional"' '- "-from-env"' '- "TENABLE_CONNECTOR_ENROLLMENT_TOKEN"' '- "720h"' '- "platform-tenable-sc"'; do
  expect "Job arg $a" "$a" "$job"
done
expect "Job: API encryption key" "name: APP_ENCRYPTION_KEY" "$job"
expect "Job: database env" "name: DB_HOST" "$job"
# The connector waits for a ConfigMap that Helm creates after the registration
# Job. The wait has an end and the volume is optional: with `helm install
# --wait` the hooks run only once the pod is ready.
order() { python3 -c '
import sys, yaml
docs = [d for d in yaml.safe_load_all(sys.stdin) if d]
get = lambda kind, end: next((d for d in docs if d["kind"] == kind and d["metadata"]["name"].endswith(end)), None)
job, mark, dep = get("Job", "tenable-connector-registration"), get("ConfigMap", "-registered"), get("Deployment", "tenable-connector")
if not mark:
    sys.exit("no ConfigMap after the Job")
j, m = job["metadata"]["annotations"], mark["metadata"]["annotations"]
spec = dep["spec"]["template"]["spec"]
vol = next(v for v in spec["volumes"] if (v.get("configMap") or {}).get("name") == mark["metadata"]["name"])
wait = spec["initContainers"][0]
ok = (m["helm.sh/hook"] == j["helm.sh/hook"] and int(m["helm.sh/hook-weight"]) > int(j["helm.sh/hook-weight"])
      and "hook-succeeded" not in m["helm.sh/hook-delete-policy"] and vol["configMap"].get("optional") is True
      and any(v["name"] == vol["name"] for v in wait["volumeMounts"]))
if not ok:
    sys.exit("the pod does not wait for the Job")
print(wait["args"][0])'; }
if script="$(render "${on[@]}" | order)"; then
  pass "Deployment: waits for the registration Job"
else
  fail "Deployment: waits for the registration Job"
  script="exit 1"
fi
# The script itself, on scratch directories and with a sleep that takes no time.
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/registered" "$tmp/data/state/identity"
waits() { # prints the exit code, how often it slept, and its output
  : >"$tmp/slept"
  local out code=0 run="$script"
  run="${run//\/registered\//$tmp/registered/}"
  run="${run//\/var\/lib\/openctem\//$tmp/data/}"
  out="$(timeout 20 sh -c "sleep() { echo x >>$tmp/slept; }
$run")" || code=$?
  echo "$code $(wc -l <"$tmp/slept") $out"
}
got="$(waits)"
[[ "$got" == "0 90 "*"starts anyway"* ]] && pass "wait: goes on after 180 seconds" || fail "wait: goes on after 180 seconds: $got"
echo 1 >"$tmp/registered/done"
got="$(waits)"; [[ "$got" == "0 0 " ]] && pass "wait: none once the token is registered" || fail "wait: none once registered: $got"
rm "$tmp/registered/done"; echo '{}' >"$tmp/data/state/identity/identity.json"
got="$(waits)"; [[ "$got" == "0 0 " ]] && pass "wait: none for an enrolled connector" || fail "wait: none for an enrolled connector: $got"
expect "Deployment" "kind: Deployment" "$out"
expect "NetworkPolicy" "kind: NetworkPolicy" "$out"
expect "claim" "kind: PersistentVolumeClaim" "$out"

# 3. Deployment: no database or API secret, hardened.
dep="$(render "${on[@]}" -s templates/tenable-connector-deployment.yaml)"
for bad in DB_HOST DB_PASSWORD APP_ENCRYPTION_KEY REDIS SENSOR_KEY_PEPPER secretKeyRef envFrom; do
  reject "Deployment has no $bad" "$bad" "$dep"
done
expect "image" "image: \"ghcr.io/openctemio/connector-tenable:v0.4.0\"" "$dep"
for want in "replicas: 1" "type: Recreate" "automountServiceAccountToken: false" "readOnlyRootFilesystem: true" \
  "allowPrivilegeEscalation: false" "runAsNonRoot: true" "runAsUser: 65532" "- ALL" "type: RuntimeDefault" \
  "name: SENSOR_ENROLLMENT_TOKEN_FILE" "name: TENABLE_SC_MANAGED" "mountPath: /tmp" "mountPath: /var/lib/openctem" \
  "openctem.io/release-revision" "defaultMode: 0440" "claimName: t-openctem-tenable-connector"; do
  expect "Deployment: $want" "$want" "$dep"
done
reject "token not in the environment" "name: SENSOR_ENROLLMENT_TOKEN$" "$dep"
if grep -A1 'name: TENABLE_SC_MANAGED' <<<"$dep" | grep 'value: "1"' >/dev/null; then pass "managed mode"; else fail "managed mode"; fi
expect "deny ranges: cluster CIDRs and built-ins" 'value: "127.0.0.0/8,0.0.0.0/8,169.254.0.0/16,::1/128,fe80::/10,10.42.0.0/16,10.43.0.0/16"' "$dep"
rev2="$(helm template t "$chart" --set api.appEnv=development "${on[@]}" -s templates/tenable-connector-deployment.yaml 2>&1)"
expect "revision annotation" 'openctem.io/release-revision: "1"' "$rev2"

# 4. NetworkPolicy: no ingress, no pod selectors for datastores, deny ranges excepted.
np="$(render "${on[@]}" -s templates/tenable-connector-networkpolicy.yaml)"
expect "policy: Ingress listed with no rule" "- Ingress" "$np"
reject "policy: no ingress rule" "ingress:" "$np"
reject "policy: no database pods" "postgres" "$np"
reject "policy: no redis pods" "redis" "$np"
reject "policy: no API pods" "component: api" "$np"
expect "policy: cluster CIDR excepted" "- 10.42.0.0/16" "$np"
expect "policy: service CIDR excepted" "- 10.43.0.0/16" "$np"
expect "policy: metadata range excepted" "- 169.254.0.0/16" "$np"
np2="$(render "${on[@]}" --set 'tenableConnector.networkPolicy.tenableCIDRs={203.0.113.0/24}' -s templates/tenable-connector-networkpolicy.yaml)"
expect "policy: explicit CIDR" 'cidr: "203.0.113.0/24"' "$np2"
reject "policy: explicit CIDRs replace the internet" "0.0.0.0/0" "$np2"

# 5. Options and refusals.
out="$(render "${on[@]}" --set tenableConnector.existingSecret=mine)"
reject "existingSecret: no Secret rendered" "tenable-connector-enrollment" "$out"
expect "existingSecret: referenced" "name: mine" "$out"
out="$(render "${on[@]}" --set tenableConnector.persistence.enabled=false -s templates/tenable-connector-deployment.yaml)"
expect "no persistence: emptyDir" "emptyDir: {}" "$out"
out="$(render "${on[@]}" --set tenableConnector.jobSigning.root=SHA256:0000000000000000000000000000000000000000000000000000000000000000 -s templates/tenable-connector-deployment.yaml)"
expect "pin: root file" "name: SENSOR_JOB_SIGNING_ROOT_FILE" "$out"
must_fail "bad pin refused" "must be the offline root's key id" --set tenableConnector.enabled=true --set tenableConnector.apiUrl=https://x.example.com --set tenableConnector.jobSigning.root=nope
must_fail "no https URL refused" "needs tenableConnector.apiUrl" --set tenableConnector.enabled=true
must_fail "http URL refused" "needs tenableConnector.apiUrl" --set tenableConnector.enabled=true --set tenableConnector.apiUrl=http://x.example.com
must_fail "production needs deny ranges" "needs tenableConnector.denyRanges" --set api.appEnv=production --set tenableConnector.enabled=true --set tenableConnector.apiUrl=https://x.example.com

echo
if [ "$fails" -ne 0 ]; then echo "$fails check(s) failed"; exit 1; fi
echo "all checks passed"
