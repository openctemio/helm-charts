#!/usr/bin/env bash
# The bundled Caddy accepts its configuration in every mode the chart offers:
# each TLS mode, console site mode and sensor routing, rendered by the chart
# and read by `caddy validate` with exactly the files its ConfigMap holds.
# A gateway file missing from the chart fails here, not in a cluster.
# Usage: tests/gateway/config.sh  (needs helm, docker, openssl, python3+PyYAML)
# Env: CHART (chart directory), IMAGE (gateway image instead of the chart's own).
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
chart="${CHART:-$here/../../charts/openctem}"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
# shellcheck source=tests/gateway/extract.sh
. "$here/extract.sh"

mkdir -p "$tmp/certs"
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj /CN=ctem.example.com \
  -addext subjectAltName=DNS:ctem.example.com,DNS:admin.example.com \
  -keyout "$tmp/certs/tls.key" -out "$tmp/certs/tls.crt" 2>/dev/null
chmod 0755 "$tmp" "$tmp/certs"
chmod 0644 "$tmp/certs/tls.key" "$tmp/certs/tls.crt"

n=0 fails=0
validate() { # validate <name> <helm args...>
  local name="$1" d="$tmp/$1" uid out
  shift
  n=$((n + 1))
  mkdir -p "$d"
  extract "$d" --set api.appEnv=development --set gateway.mode=caddy --set gateway.host=ctem.example.com \
    --set "gateway.trustedProxies={10.42.0.0/16}" \
    --set admin.loadBalancerPreservesSource=true "$@"
  mapfile -t args < "$d/args"
  mapfile -t cmd < "$d/command"
  # The console's relay list is read from the pod's own addresses unless it is
  # set; this container has no network, so it gets an empty one.
  grep -q '^OPENCTEM_ADMIN_RELAY_DENY=' "$d/env" || echo OPENCTEM_ADMIN_RELAY_DENY=none >> "$d/env"
  uid="$(awk 'prev == "--user" { split($0, a, ":"); print a[1]; exit } { prev = $0 }' "$d/args")"
  if out="$(docker run --rm --network none "${args[@]}" --env-file "$d/env" \
    -v "$d/etc-caddy:/etc/caddy:ro" -v "$tmp/certs:/certs:ro" \
    --tmpfs "/data:uid=$uid,gid=$uid" --tmpfs "/config:uid=$uid,gid=$uid" --tmpfs /tmp \
    --entrypoint "${cmd[0]}" "${IMAGE:-$(cat "$d/image")}" "${cmd[@]:1}" \
    caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile 2>&1)"; then
    echo "ok   - $name"
  else
    echo "FAIL - $name: $(tail -n 1 <<<"$out")"
    fails=$((fails + 1))
  fi
}

for tls in internal acme files http; do
  t=(--set "gateway.caddy.tls.mode=$tls")
  sensors=(off alpn passthrough)
  case "$tls" in
    acme) t+=(--set gateway.caddy.tls.acme.email=ops@example.com) ;;
    files) t+=(--set gateway.caddy.tls.files.secretName=octem-tls) ;;
    http) t+=(--set gateway.caddy.tls.allowPlainHttp=true); sensors=(off) ;; # the chart refuses the others
  esac
  for site in port host off; do
    s=(--set "admin.site.mode=$site")
    [ "$site" = host ] && s+=(--set admin.site.host=admin.example.com)
    for sensor in "${sensors[@]}"; do
      g=(--set "gateway.caddy.sensorGateway=$sensor")
      [ "$sensor" = passthrough ] && g+=(--set api.sensorTransport.publicHost=sensors.example.com:443)
      validate "tls-$tls.console-$site.sensors-$sensor" "${t[@]}" "${s[@]}" "${g[@]}"
    done
  done
done

if [ "$fails" -gt 0 ]; then
  echo "$fails of $n configurations refused"
  exit 1
fi
echo "all $n gateway configurations accepted"
