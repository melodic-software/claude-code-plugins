#!/usr/bin/env bash
set -euo pipefail
shopt -s inherit_errexit

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
# shellcheck source=scripts/lib/suite-shards.sh
. "$ROOT/scripts/lib/suite-shards.sh"
# shellcheck source=scripts/lib/suite-toolchains.sh
. "$ROOT/scripts/lib/suite-toolchains.sh"

SUITES="${SUITES:-[]}"
PER_SHARD="${PER_SHARD:-8}"
MAX_SHARDS="${MAX_SHARDS:-16}"
SECONDS_LIST="${SECONDS_LIST:-$ROOT/scripts/suite-seconds.txt}"
OUT="${GITHUB_OUTPUT:-}"

count=$(jq length <<<"$SUITES")
if ((count == 0)); then
  list='["none"]'
  needs="{}"
else
  shards=$(((count + PER_SHARD - 1) / PER_SHARD))
  ((shards <= MAX_SHARDS)) || shards=$MAX_SHARDS
  list=$(jq -nc --argjson n "$shards" '[range(1; $n + 1) | "scope-\(.)"]')

  assignments=$(jq -r '.[]' <<<"$SUITES" | suite_shards::assign "$shards" "$SECONDS_LIST")

  needs=$(awk -F '\t' -v shards="$shards" -v order="$SUITE_TOOLCHAIN_ORDER" '
    BEGIN { nt = split(order, tc, " ") }
    FILENAME == ARGV[1] { sh[FNR] = $1; next }
    NF {
      s = sh[FNR]
      n = split($2, w, " ")
      for (i = 1; i <= n; i++) if (w[i] != "") has[s, w[i]] = 1
    }
    END {
      out = "{"
      for (s = 0; s < shards; s++) {
        t = ""
        for (i = 1; i <= nt; i++) if ((s, tc[i]) in has) t = t (t == "" ? "" : " ") tc[i]
        out = out (s ? "," : "") "\"scope-" (s + 1) "\":\"" t "\""
      }
      printf "%s}\n", out
    }
  ' <(printf '%s\n' "$assignments") <(awk -F '\t' '{ print $2 }' <<<"$assignments" | suite_toolchains::map_stream))
fi

if [[ -n "$OUT" ]]; then
  printf 'list=%s\nneeds=%s\n' "$list" "$needs" >>"$OUT"
else
  printf 'list=%s\nneeds=%s\n' "$list" "$needs"
fi
