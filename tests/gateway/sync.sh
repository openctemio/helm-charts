#!/usr/bin/env bash
# sync-gateway.sh: a release's new gateway file reaches the chart, a dropped
# one leaves it, and a ref without gateway files changes nothing.
# Uses a small local repository; needs git only.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fails=0
pass() { echo "ok   - $1"; }
fail() { echo "FAIL - $1"; fails=$((fails + 1)); }

# A copy of the script and of the chart's gateway files, and a release to read.
mkdir -p "$tmp/chart/scripts" "$tmp/chart/charts/openctem/files"
cp "$root/scripts/sync-gateway.sh" "$tmp/chart/scripts/"
cp -R "$root/charts/openctem/files/gateway" "$tmp/chart/charts/openctem/files/"
dest="$tmp/chart/charts/openctem/files/gateway"
repo="$tmp/repo"
g() { git -C "$repo" -c user.name=t -c user.email=t@example.com "$@"; }
mkdir -p "$repo/server/deploy"
g init -q
echo x > "$repo/README"
g add -A && g commit -qm "no gateway" && g tag v1.0.0
cp -R "$dest" "$repo/server/deploy/gateway"
echo new > "$repo/server/deploy/gateway/admin/another.names"
rm "$repo/server/deploy/gateway/sensors/passthrough.wrappers"
g add -A && g commit -qm gateway && g tag v1.1.0
rm "$repo/server/deploy/gateway/Caddyfile"
g add -A && g commit -qm "no Caddyfile" && g tag v1.2.0

sync() { PLATFORM_REPO="file://$repo" bash "$tmp/chart/scripts/sync-gateway.sh" "$1" < /dev/null > "$tmp/log" 2>&1; }
state() { (cd "$dest" && find . -type f -exec sha256sum {} + | sort); }
before="$(state)"
for ref in v1.0.0 v1.2.0 v9.9.9; do
  if sync "$ref"; then fail "$ref (no usable gateway) was accepted"
  elif [ "$before" != "$(state)" ]; then fail "$ref (no usable gateway) changed the chart"
  else pass "$ref (no usable gateway) is refused, the chart's files are unchanged"; fi
done
if sync v1.1.0 && [ -f "$dest/admin/another.names" ]; then pass "a new gateway file is copied"; else fail "a new gateway file is not copied"; cat "$tmp/log"; fi
if [ ! -e "$dest/sensors/passthrough.wrappers" ]; then pass "a dropped gateway file is removed"; else fail "a dropped gateway file stayed"; fi
if [ -f "$dest/modes/http.site" ]; then pass "the chart's own files stay"; else fail "the chart's own files are gone"; fi
[ "$fails" -eq 0 ]
