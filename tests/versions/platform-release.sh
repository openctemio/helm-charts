#!/usr/bin/env bash
# Tests for scripts/check-platform-release.sh with made-up releases (no network).
# Usage: tests/versions/platform-release.sh
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
fails=0
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
printf 'apiVersion: v2\nname: openctem\nversion: 0.10.0\nappVersion: "v0.37.0"\n' >"$tmp/Chart.yaml"

ago() { date -u -d "$1 hours ago" +%Y-%m-%dT%H:%M:%SZ; }
expect() { # NAME EXIT TEXT RELEASES
  local out code=0
  out="$(CHART_DIR="$tmp" RELEASES="$4" bash "$root/scripts/check-platform-release.sh" 2>&1)" || code=$?
  if [ "$code" = "$2" ] && grep -qF -- "$3" <<<"$out"; then
    echo "ok   - $1"
  else
    echo "FAIL - $1: exit $code, want $2 with \"$3\": $out"
    fails=$((fails + 1))
  fi
}

expect "the chart is current" 0 "ok: appVersion v0.37.0, newest release v0.37.0" \
  "v0.37.0 $(ago 90)
v0.36.5 $(ago 120)"
expect "one new release, within the grace" 0 "::notice::" \
  "v0.38.0 $(ago 10)
v0.37.0 $(ago 90)"
expect "one new release, past the grace" 1 "behind for 13h, since OpenCTEM v0.38.0" \
  "v0.38.0 $(ago 13)
v0.37.0 $(ago 90)"
expect "a second release does not start the grace again" 1 "since OpenCTEM v0.38.0 (2 newer release(s), the newest is v0.38.1)" \
  "v0.38.1 $(ago 1)
v0.38.0 $(ago 13)
v0.37.0 $(ago 90)"
expect "v0.100.0 is newer than v0.37.0" 1 "the newest is v0.100.0" \
  "v0.100.0 $(ago 13)
v0.37.0 $(ago 90)"
expect "a late fix of an older version does not count" 0 "ok: appVersion v0.37.0" \
  "v0.36.6 $(ago 20)
v0.37.0 $(ago 90)"
expect "a chart newer than every release" 0 "ok: appVersion v0.37.0, newest release v0.36.5" \
  "v0.36.5 $(ago 90)"
expect "no release could be read" 1 "could not read the OpenCTEM releases" ""

if [ "$fails" -gt 0 ]; then
  echo "$fails failed"
  exit 1
fi
echo "all platform release checks passed"
