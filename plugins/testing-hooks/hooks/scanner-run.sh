# GENERATED from plugins/testing/hooks/scanner-run.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# shellcheck shell=bash
# shellcheck disable=SC2034,SC2154 # HOOK_DIR and SCANNER come from the hook; DATA and SCAN_RC go back to it

case "${TESTING_OSTYPE:-${OSTYPE:-}}" in
  msys* | cygwin*) type -P jq >/dev/null && jq() { command jq -b "$@"; } ;;
  *) ;;
esac

testing::fields() {
  local in="$1" prog="" e v
  shift
  for e in "$@"; do prog+="${prog:+, }((${e}) // \"\" | tostring | gsub(\"\\u0000\"; \"\")), \"\\u0000\""; done
  FIELDS=()
  while IFS= read -r -d '' v; do FIELDS+=("$v"); done < <(jq -j "$prog" <<<"$in" 2>/dev/null)
  ((${#FIELDS[@]} == $#))
}

testing::data_dir() {
  local rest
  DATA="${CLAUDE_PLUGIN_DATA:-}"
  [[ -z "$DATA" ]] || return 0
  DATA="${XDG_STATE_HOME:-${HOME:-}/.local/state}/claude-testing"
  rest="$(cd "$HOOK_DIR/.." && pwd)"
  rest="${rest#"${HOME:-}"/.claude/plugins/cache/}"
  if [[ "$rest" =~ ^([^/]+)/(testing(-hooks)?)/[^/]+$ ]]; then
    DATA="${HOME:-}/.claude/plugins/data/${BASH_REMATCH[2]}-${BASH_REMATCH[1]//[^A-Za-z0-9_-]/-}"
  fi
}

testing::run_scanner() {
  local t="$1" out="$2"
  shift 2
  testing::run_bounded "$t" "$out" - bash "$SCANNER" "$@"
}

testing::run_bounded() {
  local t="$1" out="$2" err="$3" pid watchdog
  shift 3
  set -m
  if [[ "$err" == - ]]; then
    "$@" >"$out" 2>&1 &
  else
    "$@" >"$out" 2>"$err" &
  fi
  pid=$!
  set +m
  (
    trap 'kill "$s"; wait "$s"; exit' TERM
    sleep "$t" &
    s=$!
    wait "$s"
    trap '' TERM
    : >"$out.timeout"
    if pkill -TERM -P "$pid"; then
      for ((i = 0; i < 10; i++)); do
        kill -0 "$pid" || break
        sleep 0.1
      done
    fi
    kill -TERM -- "-$pid"
    for ((i = 0; i < 50; i++)); do
      kill -0 -- "-$pid" || exit
      sleep 0.1
    done
    kill -KILL -- "-$pid"
  ) >/dev/null 2>&1 &
  watchdog=$!
  wait "$pid"
  SCAN_RC=$?
  kill "$watchdog" 2>/dev/null
  wait "$watchdog"
  if [[ -e "$out.timeout" ]]; then
    rm -f "$out.timeout"
    ((SCAN_RC > 128)) || SCAN_RC=143
  fi
}
