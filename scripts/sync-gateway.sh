#!/usr/bin/env bash
# sync-gateway.sh: copy the OpenCTEM gateway files into the chart.
#
# The bundled Caddy (gateway.mode=caddy) runs the docker-compose gateway's
# files from openctemio/openctem `server/deploy/gateway/` (`api/deploy/gateway/`
# in commits before the backend directory rename), byte for byte:
#   Caddyfile     routing, access-log redaction, headers
#   planes.caddy  the API planes, GENERATED there from the API's plane table
#                 (OpenCTEM RFC-041); the chart's Ingress/HTTPRoute path lists
#                 are read from it at render time
#   entrypoint.sh TLS-mode validation
#   servers.common listener protocols and client-address rules, imported by the Caddyfile
#   admin/        the platform console's own site (OPENCTEM_ADMIN_SITE)
#   sensors/      layer-4 routing of the sensor host (sensor protocol v3,
#                 OpenCTEM RFC-059), imported by the Caddyfile
# The TLS mode files (files/gateway/modes/) stay chart-owned: the chart serves
# port 80 only in modes acme and http, so its internal/files modes do not
# import the compose file's port-80 redirect.
#
#   scripts/sync-gateway.sh            copy from the openctem `develop` branch
#   scripts/sync-gateway.sh <ref>      copy from a branch, tag or commit
#
# It records the resolved commit in files/gateway/UPSTREAM, which
# tests/gateway/upstream.sh (CI) checks the copies against. Never edit the
# copies here: change the monorepo, then re-run this script.
#
# Override for tests: PLATFORM_REPO (any git URL or path).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEST="$ROOT/charts/openctem/files/gateway"
PLATFORM_REPO="${PLATFORM_REPO:-https://github.com/openctemio/openctem.git}"
ref="${1:-develop}"
files=(Caddyfile planes.caddy entrypoint.sh servers.common sensors/off.wrappers sensors/alpn.wrappers sensors/passthrough.wrappers admin/off.site admin/off.tenant admin/on.site admin/on.tenant)

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
git -C "$tmp" init -q
git -C "$tmp" fetch -q --depth 1 "$PLATFORM_REPO" "$ref"
sha="$(git -C "$tmp" rev-parse "FETCH_HEAD^{commit}")"
# The Go backend directory is server/ since the rename after v0.20.x; older
# refs (release tags up to v0.20.x) still have api/.
src=server/deploy/gateway
git -C "$tmp" cat-file -e "FETCH_HEAD:$src" 2>/dev/null || src=api/deploy/gateway

mkdir -p "$DEST/sensors" "$DEST/admin"
for f in "${files[@]}"; do
  git -C "$tmp" show "FETCH_HEAD:$src/$f" > "$DEST/$f"
done
chmod 0644 "$DEST/Caddyfile" "$DEST/planes.caddy"

cat > "$DEST/UPSTREAM" <<EOF
# The gateway files listed below are copies of openctemio/openctem
# $src at this commit. Do not edit them here: change the
# monorepo, then run scripts/sync-gateway.sh <ref>. CI
# (tests/gateway/upstream.sh) fails when a copy differs from this commit.
commit=$sha
files=${files[*]}
EOF
echo "synced ${files[*]} from $ref ($sha)"
