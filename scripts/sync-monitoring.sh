#!/usr/bin/env bash
# sync-monitoring.sh: copy the OpenCTEM alert rules into the chart.
#
# monitoring.prometheusRule renders a PrometheusRule from the rules the
# docker-compose monitoring stack uses, byte for byte:
# openctemio/openctem deploy/observability/prometheus/rules/openctem.yml
# (runbooks: api/docs/operations/monitoring.md there).
#
#   scripts/sync-monitoring.sh vX.Y.Z     copy from a release (what the chart ships)
#   scripts/sync-monitoring.sh <ref>      copy from a branch or commit (default develop)
#
# It records the release tag (or the resolved commit) and the sha256 of the
# copy in files/monitoring/UPSTREAM, which
# tests/monitoring/run.sh (CI) checks the copy against. Never edit the copy
# here: change the monorepo, then re-run this script.
#
# Override for tests: PLATFORM_REPO (any git URL or path).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEST="$ROOT/charts/openctem/files/monitoring"
PLATFORM_REPO="${PLATFORM_REPO:-https://github.com/openctemio/openctem.git}"
ref="${1:-develop}"
src="deploy/observability/prometheus/rules/openctem.yml"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
git -C "$tmp" init -q
git -C "$tmp" fetch -q --depth 1 "$PLATFORM_REPO" "$ref"
sha="$(git -C "$tmp" rev-parse "FETCH_HEAD^{commit}")"

mkdir -p "$DEST"
git -C "$tmp" show "FETCH_HEAD:$src" > "$DEST/openctem-rules.yml"
# What UPSTREAM records: a release tag as it is, anything else (a branch) as
# the commit it names now. The sha256 lines hold what was copied, so the copies
# stay checked when a tag or a commit is replaced in the OpenCTEM repository.
pin="$sha"
[[ "$ref" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] && pin="$ref"
cat > "$DEST/UPSTREAM" <<EOT
# openctem-rules.yml is a copy of openctemio/openctem $src
# at this release tag or commit. Do not edit it here: change the monorepo,
# then run scripts/sync-monitoring.sh <ref>. CI (tests/monitoring/run.sh) fails
# when the copy differs from its sha256 below or from the ref.
ref=$pin
source=$src
EOT
(cd "$DEST" && sha256sum openctem-rules.yml) >> "$DEST/UPSTREAM"
echo "synced $src from $ref ($sha)"
