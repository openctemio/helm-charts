#!/usr/bin/env bash
# Render checks for the bundled sensor's hardening defaults and the
# sensor-local policy (OpenCTEM RFC-040 §5.7, §5.10).
# Usage: tests/sensor-hardening/run.sh  (needs helm; dependencies built)
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
chart="${CHART:-$here/../../charts/openctem}"
fails=0
pass() { echo "ok   - $1"; }
fail() { echo "FAIL - $1"; fails=$((fails + 1)); }
expect() { if grep -qF -- "$2" <<<"$3"; then pass "$1"; else fail "$1 (missing: $2)"; fi; }
reject() { if grep -qF -- "$2" <<<"$3"; then fail "$1 (unexpected: $2)"; else pass "$1"; fi; }

base=(--set api.appEnv=development --set sensor.enabled=true --set sensor.allowInsecureHTTP=true --set sensor.apiKey=rda_test)
render() { helm template t "$chart" "${base[@]}" -s templates/sensor-deployment.yaml "$@" 2>&1; }
renderAll() { helm template t "$chart" "${base[@]}" "$@" 2>&1; }

# 1. Hardened by default.
out="$(render)"
expect "runAsNonRoot" "runAsNonRoot: true" "$out"
expect "runAsUser 999 (the default image's user)" "runAsUser: 999" "$out"
expect "fsGroup 999" "fsGroup: 999" "$out"
expect "fsGroup only on a new volume (identity stays 0600)" "fsGroupChangePolicy: OnRootMismatch" "$out"
expect "seccomp: the sensor's own Localhost profile by default" "type: Localhost" "$out"
expect "seccomp RuntimeDefault when asked" "type: RuntimeDefault" "$(render --set sensor.sandbox.seccompProfile=runtime-default --set sensor.sandbox.network=auto --set sensor.sandbox.mode=auto)"
expect "no privilege escalation" "allowPrivilegeEscalation: false" "$out"
expect "read-only root filesystem" "readOnlyRootFilesystem: true" "$out"
expect "drop ALL capabilities" "- ALL" "$out"
reject "no NET_RAW by default" "NET_RAW" "$out"
for d in /tmp /var/lib/openctem; do
  expect "writable $d" "mountPath: $d" "$out"
done
split="$(render --set sensor.storageLayout=split)"
for d in /var/lib/openctem/state /var/lib/openctem/content /var/lib/openctem/outbox; do
  expect "split layout: writable $d" "mountPath: $d" "$split"
done
# The image's home holds the baked nuclei-templates release: never hidden.
reject "home directory not mounted over" "mountPath: /home/openctem" "$out"
expect "tool configuration under /tmp" "value: /tmp/.config" "$out"
expect "tool cache under /tmp" "value: /tmp/.cache" "$out"
# An fsGroup set without a policy (an older values file) still gets OnRootMismatch;
# an explicit policy is kept.
out="$(render --set sensor.podSecurityContext.fsGroupChangePolicy=null)"
expect "policy added when unset" "fsGroupChangePolicy: OnRootMismatch" "$out"
out="$(render --set sensor.podSecurityContext.fsGroupChangePolicy=Always)"
expect "explicit policy kept" "fsGroupChangePolicy: Always" "$out"
out="$(render)"
reject "no local policy by default" "SENSOR_LOCAL_POLICY" "$out"
out="$(renderAll)"
reject "no policy ConfigMap by default" "sensor-policy.yaml:" "$out"

# 2. netRaw adds NET_RAW and keeps drop ALL.
out="$(render --set sensor.netRaw=true)"
expect "netRaw: NET_RAW added" "- NET_RAW" "$out"
expect "netRaw: still drops ALL" "- ALL" "$out"

# 3. Overridable: the single-tool images' uid, and a writable root.
out="$(render --set sensor.podSecurityContext.runAsUser=1001 --set sensor.securityContext.readOnlyRootFilesystem=false)"
expect "runAsUser override" "runAsUser: 1001" "$out"
expect "readOnlyRootFilesystem override" "readOnlyRootFilesystem: false" "$out"

# 4. The local policy from values: ConfigMap, env, read-only 0444 mount,
#    and a checksum that rolls the pod on change.
out="$(renderAll --set sensor.localPolicy.enabled=true)"
expect "policy ConfigMap" "name: t-openctem-sensor-policy" "$out"
expect "policy content" "apiVersion: openctem.io/sensor-policy/v1" "$out"
expect "policy keeps custom templates off" "allow_custom_templates: false" "$out"
expect "policy keeps interactsh off" "allow_interactsh: false" "$out"
expect "SENSOR_LOCAL_POLICY env" "value: /etc/openctem/sensor-policy.yaml" "$out"
expect "read-only mount" "readOnly: true" "$out"
expect "mode 0444" "defaultMode: 0444" "$out"
expect "checksum annotation" "checksum/local-policy:" "$out"
a="$(renderAll --set sensor.localPolicy.enabled=true | grep checksum/local-policy)"
b="$(renderAll --set sensor.localPolicy.enabled=true --set-string 'sensor.localPolicy.policy=apiVersion: openctem.io/sensor-policy/v1
kill_switch: true
' | grep checksum/local-policy)"
if [[ "$a" != "$b" ]]; then pass "a changed policy changes the checksum"; else fail "a changed policy changes the checksum"; fi

# 5. An existing ConfigMap: no ConfigMap rendered, the mount names it.
out="$(renderAll --set sensor.localPolicy.enabled=true --set sensor.localPolicy.existingConfigMap=owner-policy --set sensor.localPolicy.existingConfigMapKey=policy.yaml)"
expect "existing ConfigMap mounted" "name: owner-policy" "$out"
expect "existing ConfigMap key" "key: policy.yaml" "$out"
reject "no chart ConfigMap with existingConfigMap" "name: t-openctem-sensor-policy" "$out"

# 6. Not a policy document: the render fails.
if out="$(renderAll --set sensor.localPolicy.enabled=true --set-string sensor.localPolicy.policy=foo)"; then
  fail "a non-policy document fails the render"
else
  expect "a non-policy document fails the render" "sensor.localPolicy.policy must be a sensor-local policy document" "$out"
fi

# 7. Kill switch file and extra volumes.
out="$(render --set sensor.localPolicy.killSwitchFile=/run/owner/STOP --set 'sensor.extraVolumes[0].name=owner' --set 'sensor.extraVolumes[0].hostPath.path=/etc/openctem-owner' --set 'sensor.extraVolumeMounts[0].name=owner' --set 'sensor.extraVolumeMounts[0].mountPath=/run/owner' --set 'sensor.extraVolumeMounts[0].readOnly=true')"
expect "kill switch env" "value: \"/run/owner/STOP\"" "$out"
expect "extra volume" "path: /etc/openctem-owner" "$out"
expect "extra mount" "mountPath: /run/owner" "$out"

# 8. Per-task network confinement (RFC-060) and the sensor seccomp profile.
out="$(render)"
expect "confinement required by default (fails loudly, decision D7)" "$(printf 'name: SENSOR_SANDBOX_NETWORK\n              value: "required"')" "$out"
expect "tool sandbox required by default" "$(printf 'name: SENSOR_SANDBOX\n              value: "required"')" "$out"
reject "no silent degrade by default" 'value: "auto"' "$out"
esc="$(render --set sensor.sandbox.network=auto --set sensor.sandbox.mode=auto)"
expect "escape hatch: network auto" "$(printf 'name: SENSOR_SANDBOX_NETWORK\n              value: "auto"')" "$esc"
expect "escape hatch: mode auto" "$(printf 'name: SENSOR_SANDBOX\n              value: "auto"')" "$esc"
if out2="$(render --set sensor.sandbox.mode=maybe)"; then fail "unknown sandbox.mode fails the render"; else expect "unknown sandbox.mode fails the render" "must be auto, required or off" "$out2"; fi
out="$(render)"
expect "Localhost profile by default" "type: Localhost" "$out"
expect "installer by default" "sensor-seccomp" "$(renderAll)"
reject "runtime-default: no Localhost profile" "type: Localhost" "$(render --set sensor.sandbox.seccompProfile=runtime-default --set sensor.sandbox.network=auto --set sensor.sandbox.mode=auto)"
reject "runtime-default: no installer" "sensor-seccomp" "$(renderAll --set sensor.sandbox.seccompProfile=runtime-default --set sensor.sandbox.network=auto --set sensor.sandbox.mode=auto)"
out="$(renderAll --set sensor.sandbox.seccompProfile=openctem --set sensor.sandbox.network=required)"
expect "Localhost profile" "type: Localhost" "$out"
expect "profile named by digest" "localhostProfile: openctem/sensor-" "$out"
expect "confinement required" 'value: "required"' "$out"
expect "installer DaemonSet" "kind: DaemonSet" "$out"
expect "installer image has a shell, pinned by digest (the sensor image has none)" "busybox:1.37.0@sha256:" "$out"
expect "installer writes only the openctem seccomp dir" 'path: "/var/lib/kubelet/seccomp/openctem"' "$out"
expect "installer drops capabilities" 'drop: ["ALL"]' "$out"
expect "installer has no service account token" "automountServiceAccountToken: false" "$out"
reject "installer never privileged" "privileged: true" "$out"
file="$(grep -o 'openctem/sensor-[0-9a-f]*\.json' <<<"$out" | sed -n 1p)"
expect "installer writes the file the Deployment names" "/host/$(basename "$file")" "$out"
out="$(renderAll --set sensor.sandbox.seccompProfile=openctem --set sensor.sandbox.installProfile=false)"
reject "installProfile=false: no installer" "kind: DaemonSet" "$out"
expect "installProfile=false: still Localhost" "type: Localhost" "$out"
expect "required under the sensor's own profile renders" "type: Localhost" "$(render --set sensor.sandbox.network=required)"
if out="$(render --set sensor.sandbox.seccompProfile=runtime-default)"; then
  fail "required (the default) under the runtime default profile fails the render"
else
  expect "required (the default) under the runtime default profile fails the render" "cannot work under the runtime's default seccomp profile" "$out"
fi
if out="$(render --set sensor.podSecurityContext.seccompProfile.type=Unconfined)"; then
  fail "Unconfined seccomp fails the render"
else
  expect "Unconfined seccomp fails the render" "Unconfined is refused" "$out"
fi
if out="$(render --set sensor.sandbox.network=maybe)"; then
  fail "unknown sandbox.network fails the render"
else
  expect "unknown sandbox.network fails the render" "must be auto, required or off" "$out"
fi

# 2. Resources by default (a runaway scan must not starve the platform).
out="$(render)"
expect "default CPU request" "cpu: 500m" "$out"
expect "default memory limit" "memory: 2Gi" "$out"

# 3. The sensor's NetworkPolicy (rendered with the sensor, without
#    networkPolicy.enabled): no ingress, egress to DNS, the API pods and the
#    internet minus private, cluster, CGNAT, loopback and link-local ranges.
np="$(helm template t "$chart" "${base[@]}" -s templates/sensor-networkpolicy.yaml 2>&1)"
expect "sensor NetworkPolicy rendered by default" "name: t-openctem-sensor" "$np"
expect "selects the sensor pods" "app.kubernetes.io/component: sensor" "$np"
expect "ingress and egress governed" "- Egress" "$np"
reject "no ingress rule (nothing may connect)" "ingress:" "$np"
expect "egress to DNS" "port: 53" "$np"
expect "egress to the API pods" "app.kubernetes.io/component: api" "$np"
expect "egress to the API port" "port: 8080" "$np"
for c in 10.0.0.0/8 172.16.0.0/12 192.168.0.0/16 100.64.0.0/10 169.254.0.0/16 fc00::/7 fe80::/10; do
  expect "internet egress excepts $c" "- $c" "$np"
done
reject "no egress to PostgreSQL" "postgresql" "$np"
reject "no egress to Redis" "redis" "$np"
reject "no egress to PostgreSQL port" "5432" "$np"
reject "no egress to Redis port" "6379" "$np"
np="$(helm template t "$chart" "${base[@]}" -s templates/sensor-networkpolicy.yaml \
  --set 'sensor.networkPolicy.egress.extra[0].to[0].ipBlock.cidr=10.20.0.0/16' 2>&1)"
expect "extra egress rule" "cidr: 10.20.0.0/16" "$np"
expect "gateway egress with gateway.mode=caddy" "app.kubernetes.io/component: gateway" \
  "$(helm template t "$chart" "${base[@]}" --set gateway.mode=caddy --set gateway.host=o.example.com \
     --set 'gateway.trustedProxies={10.244.0.0/16}' -s templates/sensor-networkpolicy.yaml 2>&1)"
if out="$(helm template t "$chart" "${base[@]}" --set sensor.networkPolicy.enabled=false -s templates/sensor-networkpolicy.yaml 2>&1)"; then
  fail "sensor.networkPolicy.enabled=false renders no policy"
else
  expect "sensor.networkPolicy.enabled=false renders no policy" "could not find template" "$out"
fi
# The release-wide datastore policies do not admit the sensor.
all="$(renderAll --set networkPolicy.enabled=true -s templates/networkpolicy.yaml)"
for ds in postgres redis; do
  blk="$(awk -v n="t-openctem-allow-$ds" '/^---/{p=0} $0 ~ "name: "n"$"{p=1} p' <<<"$all")"
  if grep -q "operator: NotIn" <<<"$blk" && grep -q "values: \[sensor\]" <<<"$blk"; then
    pass "$ds ingress excludes the sensor pods"
  else
    fail "$ds ingress excludes the sensor pods"
  fi
done

if [[ $fails -gt 0 ]]; then echo "$fails failed"; exit 1; fi
echo "all sensor hardening checks passed"
