#!/usr/bin/env bash
# check-platform-release.sh: fail when the chart is behind the newest OpenCTEM release.
#
# The release workflow of openctemio/openctem opens the chart PR only when it
# has a token that may write here; without one it logs a warning and succeeds,
# so a chart can stay behind with nothing showing it. This check needs no such
# token: it reads the newest release and compares it with appVersion.
#
# Usage: scripts/check-platform-release.sh
#   LATEST=vX.Y.Z       the newest release (default: asked from GitHub with gh)
#   PUBLISHED=<date>    when it was published (only with LATEST)
#   GRACE_HOURS=12      how long the chart may stay behind before this fails
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
chart="$(sed -nE 's/^appVersion:[[:space:]]*"?([^"[:space:]]+)"?.*/\1/p' "${CHART_DIR:-$ROOT/charts/openctem}/Chart.yaml")"
if [ -z "$chart" ]; then echo "::error::no appVersion in Chart.yaml"; exit 1; fi

latest="${LATEST:-}"
published="${PUBLISHED:-}"
if [ -z "$latest" ]; then
  read -r latest published < <(gh api repos/openctemio/openctem/releases/latest --jq '"\(.tag_name) \(.published_at)"')
fi
if [ -z "$latest" ]; then echo "::error::could not read the newest OpenCTEM release"; exit 1; fi

# The chart is current, or names a release newer than the one marked latest.
if [ "$(printf '%s\n%s\n' "$latest" "$chart" | sort -V | tail -n 1)" = "$chart" ]; then
  echo "ok: appVersion $chart, newest release $latest"
  exit 0
fi

age=$(( ($(date +%s) - $(date -d "${published:-1970-01-01}" +%s)) / 3600 ))
if [ "$age" -lt "${GRACE_HOURS:-12}" ]; then
  echo "::notice::OpenCTEM $latest was published ${age}h ago; the chart still installs $chart"
  exit 0
fi
echo "::error::the chart installs $chart but OpenCTEM $latest is published. Open the chart PR: bump appVersion and version in charts/openctem/Chart.yaml, run scripts/sync-gateway.sh $latest and scripts/sync-monitoring.sh $latest, and add the upgrade note to the chart README."
exit 1
