#!/usr/bin/env bash
# upstream.sh: the chart's gateway files are the OpenCTEM gateway's, unchanged.
#
# files/gateway/UPSTREAM names an openctemio/openctem release tag (or commit),
# the files copied from its server/deploy/gateway/ (api/deploy/gateway/ before
# the backend directory rename) and their sha256; scripts/sync-gateway.sh
# writes it. This fails when a copy differs from its sha256 (checked first,
# without the network) or from that ref, so a hand edit here, or a copy that
# was not re-synced, cannot drift from the monorepo's generated planes.caddy or
# its access-log redaction.
#
# LATEST_REF=develop also warns (GitHub annotation, exit 0) when the pinned
# copies are behind that ref.
#
# Override for tests: PLATFORM_REPO (any git URL or path), CHART_DIR.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CHART_DIR="${CHART_DIR:-$ROOT/charts/openctem}"
PLATFORM_REPO="${PLATFORM_REPO:-https://github.com/openctemio/openctem.git}"
upstream="$CHART_DIR/files/gateway/UPSTREAM"

ref="$(sed -n 's/^ref=//p' "$upstream")"
read -r -a files <<<"$(sed -n 's/^files=//p' "$upstream")"
if ! [[ "$ref" =~ ^(v[0-9]+\.[0-9]+\.[0-9]+|[0-9a-f]{40})$ ]]; then
  echo "FAIL - $upstream: ref=$ref is neither a release tag nor a full commit id"
  exit 1
fi
for want in Caddyfile planes.caddy entrypoint.sh; do
  if [[ " ${files[*]} " != *" $want "* ]]; then
    echo "FAIL - $upstream: $want is not in files="
    exit 1
  fi
done

for f in "${files[@]}"; do
  want="$(awk -v f="$f" '$2 == f && $1 ~ /^[0-9a-f]+$/ { print $1 }' "$upstream")"
  if [ "$want" != "$(sha256sum "$CHART_DIR/files/gateway/$f" | cut -d' ' -f1)" ]; then
    echo "FAIL - files/gateway/$f does not have the sha256 in UPSTREAM. Run scripts/sync-gateway.sh <ref> instead of editing the copies."
    exit 1
  fi
done
echo "ok   - every gateway copy has its sha256"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
git -C "$tmp" init -q
git -C "$tmp" fetch -q --depth 1 "$PLATFORM_REPO" "$ref"

# The gateway directory of a commit: server/ since the backend directory
# rename, api/ before it.
gwdir() { if git -C "$tmp" cat-file -e "FETCH_HEAD:server/deploy/gateway" 2>/dev/null; then echo server/deploy/gateway; else echo api/deploy/gateway; fi; }
src="$(gwdir)"
fails=0
# Every file the release's Caddyfile can import is in the chart.
while IFS= read -r f; do
  if [[ " ${files[*]} " != *" $f "* ]]; then
    echo "FAIL - openctem@${ref:0:12} has $src/$f, which is not in the chart"
    fails=$((fails + 1))
  fi
done < <(git -C "$tmp" ls-tree -r --name-only "FETCH_HEAD:$src" | grep -E '^((admin|sensors)/[^/]+|modes/[^/]+\.(global|admin))$')
for f in "${files[@]}"; do
  if git -C "$tmp" show "FETCH_HEAD:$src/$f" | cmp -s - "$CHART_DIR/files/gateway/$f"; then
    echo "ok   - files/gateway/$f is openctem@${ref:0:12} $src/$f"
  else
    echo "FAIL - files/gateway/$f differs from openctem@${ref:0:12} $src/$f"
    git -C "$tmp" show "FETCH_HEAD:$src/$f" | diff - "$CHART_DIR/files/gateway/$f" | head -20 || true
    fails=$((fails + 1))
  fi
done
if [ "$fails" -ne 0 ]; then
  echo "Run scripts/sync-gateway.sh $ref instead of editing the copies."
  exit 1
fi

# Advisory: is the pinned ref behind the monorepo? (A warning, not a
# failure: the chart may deliberately pin a release while develop moves on.)
if [ -n "${LATEST_REF:-}" ]; then
  git -C "$tmp" fetch -q --depth 1 "$PLATFORM_REPO" "$LATEST_REF"
  src="$(gwdir)"
  for f in "${files[@]}"; do
    if ! git -C "$tmp" show "FETCH_HEAD:$src/$f" | cmp -s - "$CHART_DIR/files/gateway/$f"; then
      echo "::warning file=charts/openctem/files/gateway/$f::files/gateway/$f differs from openctem $LATEST_REF; run scripts/sync-gateway.sh $LATEST_REF"
    fi
  done
fi
