# shellcheck shell=bash

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  printf 'scripts/lib/suite-shards.sh is sourced-only\n' >&2
  exit 2
fi

if [[ -z "${SUITE_SHARDS_DEFAULT_SECONDS:-}" ]]; then
  export SUITE_SHARDS_DEFAULT_SECONDS=15
  readonly SUITE_SHARDS_DEFAULT_SECONDS
fi

suite_shards::assign() {
  local shards="${1:-}" seconds_file="${2:-}" default_seconds="${3:-$SUITE_SHARDS_DEFAULT_SECONDS}"
  [[ "$shards" =~ ^[1-9][0-9]*$ ]] || {
    printf 'suite_shards::assign: shards must be a positive integer, got: %s\n' "$shards" >&2
    return 2
  }
  [[ "$default_seconds" =~ ^[1-9][0-9]*$ ]] || {
    printf 'suite_shards::assign: default_seconds must be a positive integer, got: %s\n' "$default_seconds" >&2
    return 2
  }
  local table="/dev/null"
  [[ -n "$seconds_file" && -f "$seconds_file" ]] && table="$seconds_file"

  awk -v def="$default_seconds" '
    FILENAME == ARGV[1] {
      if ($0 !~ /^[[:blank:]]*(#|$)/ && $2 + 0 > 0) sec[$1] = $2 + 0
      next
    }
    NF {
      idx++
      w = ($0 in sec) ? sec[$0] : def
      printf "%s\t%d\t%s\n", w, idx, $0
    }
  ' "$table" - |
    LC_ALL=C sort -t $'\t' -k1,1nr -k2,2n |
    awk -F '\t' -v shards="$shards" '
      {
        w = $1 + 0
        best = 0
        for (sh = 1; sh < shards; sh++) {
          if (load[sh] + 0 < load[best] + 0) best = sh
        }
        load[best] += w
        printf "%d\t%s\n", best, $3
      }
    '
}
