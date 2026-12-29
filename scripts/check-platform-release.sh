#!/usr/bin/env bash
# check-platform-release.sh: fail when the chart is behind the newest OpenCTEM release.
#
# The release workflow of openctemio/openctem opens the chart PR only when it
# has a token that may write here; without one it logs a warning and succeeds,
# so a chart can stay behind with nothing showing it. This check needs no such
# token: it reads the newest release and compares it with appVersion.
#
# The grace counts from the OLDEST release newer than appVersion. Counted from
# the newest one, every further release would start it again and hide a chart
# that is behind.
#
# Usage: scripts/check-platform-release.sh
#   RELEASES="vX.Y.Z <date>
#   vX.Y.Z <date>"      the releases and when they were published
#                       (default: asked from GitHub with gh)
#   GRACE_HOURS=12      how long the chart may stay behind before this fails
#   CHART_DIR=<dir>     the chart (default: charts/openctem)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
chart="$(sed -nE 's/^appVersion:[[:space:]]*"?([^"[:space:]]+)"?.*/\1/p' "${CHART_DIR:-$ROOT/charts/openctem}/Chart.yaml")"
if [ -z "$chart" ]; then echo "::error::no appVersion in Chart.yaml"; exit 1; fi

if [ -z "${RELEASES+set}" ]; then
  RELEASES="$(gh api 'repos/openctemio/openctem/releases?per_page=100' \
    --jq '.[] | select((.draft or .prerelease) | not) | "\(.tag_name) \(.published_at)"')"
fi
# Only vX.Y.Z tags, oldest version first.
releases="$(grep -E '^v[0-9]+\.[0-9]+\.[0-9]+ [^ ]+$' <<<"$RELEASES" | sort -V || true)"
if [ -z "$releases" ]; then echo "::error::could not read the OpenCTEM releases"; exit 1; fi
latest="$(tail -n 1 <<<"$releases")"; latest="${latest%% *}"

# Every release newer than the chart: how many, and the first published one.
behind=0 since="" first=""
while read -r tag published; do
  [ "$tag" != "$chart" ] || continue
  [ "$(printf '%s\n%s\n' "$tag" "$chart" | sort -V | tail -n 1)" = "$tag" ] || continue
  at="$(date -d "$published" +%s)"
  behind=$((behind + 1))
  if [ -z "$since" ] || [ "$at" -lt "$since" ]; then since="$at" first="$tag"; fi
done <<<"$releases"

if [ "$behind" -eq 0 ]; then
  echo "ok: appVersion $chart, newest release $latest"
  exit 0
fi

age=$((($(date +%s) - since) / 3600))
if [ "$age" -lt "${GRACE_HOURS:-12}" ]; then
  echo "::notice::the chart installs $chart; OpenCTEM $first was published ${age}h ago, the newest release is $latest"
  exit 0
fi
echo "::error::the chart installs $chart and has been behind for ${age}h, since OpenCTEM $first ($behind newer release(s), the newest is $latest). Open the chart PR: bump appVersion and version in charts/openctem/Chart.yaml, run scripts/sync-gateway.sh $latest and scripts/sync-monitoring.sh $latest, and add the upgrade note to the chart README."
exit 1
