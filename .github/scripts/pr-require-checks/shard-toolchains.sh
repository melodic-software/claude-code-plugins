#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
# shellcheck source=../../../scripts/lib/suite-toolchains.sh
. "$ROOT/scripts/lib/suite-toolchains.sh"

SUITES="${SUITES:-[]}"
PER_SHARD="${PER_SHARD:-8}"
MAX_SHARDS="${MAX_SHARDS:-12}"
SECONDS_LIST="${SECONDS_LIST:-$ROOT/scripts/suite-seconds.txt}"
OUT="${GITHUB_OUTPUT:-}"

count=$(jq length <<<"$SUITES")
if ((count == 0)); then
  list="[]"
  needs="{}"
else
  shards=$(((count + PER_SHARD - 1) / PER_SHARD))
  ((shards <= MAX_SHARDS)) || shards=$MAX_SHARDS
  list=$(jq -nc --argjson n "$shards" '[range($n)]')

  if [[ -f "$SECONDS_LIST" ]]; then
    sorted=$(jq -r '.[]' <<<"$SUITES" \
      | awk 'NR == FNR { if (!/^#/) s[$1] = $2; next } { print ($0 in s ? s[$0] : 0) "\t" $0 }' "$SECONDS_LIST" - \
      | sort -s -t $'\t' -k1,1nr | cut -f2-)
  else
    sorted=$(jq -r '.[]' <<<"$SUITES")
  fi

  needs=$(suite_toolchains::map_stream <<<"$sorted" \
    | awk -F '\t' -v shards="$shards" -v order="$SUITE_TOOLCHAIN_ORDER" '
      BEGIN { nt = split(order, tc, " ") }
      NF {
        sh = (NR - 1) % shards
        n = split($2, w, " ")
        for (i = 1; i <= n; i++) if (w[i] != "") has[sh, w[i]] = 1
      }
      END {
        out = "{"
        for (sh = 0; sh < shards; sh++) {
          s = ""
          for (i = 1; i <= nt; i++) if ((sh, tc[i]) in has) s = s (s == "" ? "" : " ") tc[i]
          out = out (sh ? "," : "") "\"" sh "\":\"" s "\""
        }
        printf "%s}\n", out
      }
    ')
fi

if [[ -n "$OUT" ]]; then
  printf 'list=%s\nneeds=%s\n' "$list" "$needs" >>"$OUT"
else
  printf 'list=%s\nneeds=%s\n' "$list" "$needs"
fi
