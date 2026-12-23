#!/usr/bin/env bash
# After a failed kind run: the logs of the API, PostgreSQL and the sensor, of
# the running containers and of the ones before them (--previous), so that a
# crash in the middle of an install can be explained afterwards.
#   tests/kind/logs.sh <namespace> <release>
set -uo pipefail

ns="${1:?usage: logs.sh <namespace> <release>}"
rel="${2:?usage: logs.sh <namespace> <release>}"
lines="${LOG_LINES:-1500}"

pods="$(kubectl -n "$ns" get pods -o name | grep -E "^pod/$rel-(openctem-(api|sensor)-|postgresql-)" || true)"
[[ -n "$pods" ]] || echo "no API, PostgreSQL or sensor pod in $ns"
for pod in $pods; do
  for c in $(kubectl -n "$ns" get "$pod" -o jsonpath='{.spec.initContainers[*].name} {.spec.containers[*].name}'); do
    for prev in "" --previous; do
      # shellcheck disable=SC2086 # $prev is empty or one flag
      out="$(kubectl -n "$ns" logs "$pod" -c "$c" --timestamps --tail="$lines" $prev 2>&1)" || {
        [[ -n "$prev" ]] || printf '== %s %s: %s\n' "$pod" "$c" "$out"
        continue
      }
      printf '::group::%s %s %s\n%s\n::endgroup::\n' "$pod" "$c" "$prev" "$out"
    done
  done
done
