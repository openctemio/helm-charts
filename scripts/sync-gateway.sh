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
#   modes/*.global, modes/*.admin   the TLS modes' settings, except the main site's
# Every file of admin/ and sensors/ is copied, whatever its name: a gateway
# release can add one, and Caddy refuses a configuration whose import is missing.
# The main site's TLS mode files (files/gateway/modes/*.site) stay chart-owned:
# the chart serves port 80 only in modes acme and http, so its internal/files
# modes do not import the compose file's port-80 redirect.
#
#   scripts/sync-gateway.sh vX.Y.Z     copy from a release (what the chart ships)
#   scripts/sync-gateway.sh <ref>      copy from a branch or commit (default develop)
#
# It records the release tag (or the resolved commit) and the sha256 of each
# copy in files/gateway/UPSTREAM, which
# tests/gateway/upstream.sh (CI) checks the copies against. Never edit the
# copies here: change the monorepo, then re-run this script.
#
# Override for tests: PLATFORM_REPO (any git URL or path).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEST="$ROOT/charts/openctem/files/gateway"
PLATFORM_REPO="${PLATFORM_REPO:-https://github.com/openctemio/openctem.git}"
ref="${1:-develop}"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
git -C "$tmp" init -q
git -C "$tmp" fetch -q --depth 1 "$PLATFORM_REPO" "$ref"
sha="$(git -C "$tmp" rev-parse "FETCH_HEAD^{commit}")"
# The Go backend directory is server/ since the rename after v0.20.x; older
# refs (release tags up to v0.20.x) still have api/.
src=server/deploy/gateway
git -C "$tmp" cat-file -e "FETCH_HEAD:$src" 2>/dev/null || src=api/deploy/gateway

mapfile -t files < <(git -C "$tmp" ls-tree -r --name-only "FETCH_HEAD:$src" |
  grep -E '^(Caddyfile|planes\.caddy|entrypoint\.sh|servers\.common|(admin|sensors)/[^/]+|modes/[^/]+\.(global|admin))$')

# Everything is read into a new directory first; the chart's copies are
# replaced only when all of it is there.
for want in Caddyfile planes.caddy entrypoint.sh; do
  if [[ " ${files[*]} " != *" $want "* ]]; then
    echo "$ref has no $src/$want: the chart's gateway files are unchanged" >&2
    exit 1
  fi
done
mkdir -p "$tmp/new/sensors" "$tmp/new/admin" "$tmp/new/modes"
for f in "${files[@]}"; do
  git -C "$tmp" show "FETCH_HEAD:$src/$f" > "$tmp/new/$f"
done

mkdir -p "$DEST/sensors" "$DEST/admin" "$DEST/modes"
# A file the release no longer has must not stay in the chart.
rm -f "$DEST"/admin/* "$DEST"/sensors/* "$DEST"/modes/*.global "$DEST"/modes/*.admin
cp -R "$tmp/new/." "$DEST/"
chmod 0644 "$DEST/Caddyfile" "$DEST/planes.caddy"

# What UPSTREAM records: a release tag as it is, anything else (a branch) as
# the commit it names now. The sha256 lines hold what was copied, so the copies
# stay checked when a tag or a commit is replaced in the OpenCTEM repository.
pin="$sha"
[[ "$ref" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] && pin="$ref"
cat > "$DEST/UPSTREAM" <<EOF
# The gateway files listed below are copies of openctemio/openctem
# $src at this release tag or commit. Do not edit them here:
# change the monorepo, then run scripts/sync-gateway.sh <ref>. CI
# (tests/gateway/upstream.sh) fails when a copy differs from its sha256 below
# or from the ref.
ref=$pin
files=${files[*]}
EOF
(cd "$DEST" && sha256sum "${files[@]}") >> "$DEST/UPSTREAM"
echo "synced ${files[*]} from $ref ($sha)"
