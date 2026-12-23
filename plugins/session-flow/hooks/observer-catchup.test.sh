#!/usr/bin/env bash
# test-scope: plugins/session-flow/hooks/hooks.json

set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TMP="$(mktemp -d)" || exit 2
trap 'rm -rf -- "${TMP:?}"' EXIT
JQ="$(command -v jq)" || {
  echo "observer-catchup: jq not found on PATH" >&2
  exit 2
}
mkdir "$TMP/bin"
printf '#!/usr/bin/env bash\n: >"%s/mark"\nexec "%s" "$@"\n' "$TMP" "$JQ" >"$TMP/bin/jq"
chmod +x "$TMP/bin/jq"

pass=0 fail=0
gate_passes() {
  rm -f -- "$TMP/mark"
  env -i PATH="$TMP/bin:$PATH" HOME="$TMP" CLAUDE_PLUGIN_OPTION_OBSERVER_ENABLED=true "$@" \
    bash "$HOOK_DIR/observer-catchup.sh" <<<'{"source":"compact"}' >/dev/null 2>&1
  [[ -e $TMP/mark ]]
}

UNSET='<unset>'
for att in "$UNSET" 0 1 true; do
  for ep in "$UNSET" cli sdk-cli claude-desktop; do
    envs=()
    [[ $att == "$UNSET" ]] || envs+=("CLAUDE_CODE_SESSION_ATTENDED=$att")
    [[ $ep == "$UNSET" ]] || envs+=("CLAUDE_CODE_ENTRYPOINT=$ep")
    new=no got=no
    [[ $att == 1 && $ep != sdk-cli ]] && new=yes
    gate_passes ${envs[@]+"${envs[@]}"} && got=yes
    cell="ATTENDED=$att ENTRYPOINT=$ep"
    if [[ $got == "$new" ]]; then
      pass=$((pass + 1))
      echo "ok   $cell arms=$got"
    else
      fail=$((fail + 1))
      echo "FAIL $cell: want arms=$new, got $got"
    fi
  done
done

STUB="$TMP/plugin"
mkdir -p "$STUB/hooks" "$STUB/lib" "$STUB/skills/running-retro/scripts" "$TMP/repo" "$TMP/plain"
cp "$HOOK_DIR/observer-catchup.sh" "$HOOK_DIR/session-attended.sh" "$HOOK_DIR/session-attended.env" "$STUB/hooks/"
cp "$HOOK_DIR/../lib/python-probe.sh" "$STUB/lib/"
printf 'import pathlib, sys\npathlib.Path(sys.argv[sys.argv.index("--work-dir") + 1] + ".ledger").write_text(sys.argv[sys.argv.index("--ledger-dir") + 1])\n' \
  >"$STUB/skills/running-retro/scripts/arm_observer.py"
git init -q "$TMP/repo"

ledger_dir_for() {
  rm -f -- "$TMP/data/session-flow-observer.ledger"
  mkdir -p "$TMP/data"
  env GIT_CEILING_DIRECTORIES="$TMP" CLAUDE_PLUGIN_OPTION_OBSERVER_ENABLED=true CLAUDE_CODE_SESSION_ATTENDED=1 \
    CLAUDE_CODE_ENTRYPOINT=cli CLAUDE_PLUGIN_DATA="$TMP/data" CLAUDE_PROJECT_DIR="$1" \
    bash -c "${2:-} source \"\$0\"" "$STUB/hooks/observer-catchup.sh" <<<'{"source":"startup","transcript_path":"/t.jsonl","session_id":"s"}' >/dev/null 2>&1
  sed 's|\\|/|g' "$TMP/data/session-flow-observer.ledger" 2>/dev/null
}
assert_ledger() {
  local label="$1" project="$2" want="$3" setup="${4:-}" got
  got="$(ledger_dir_for "$project" "$setup")"
  if [[ $got == *"$want" ]]; then
    pass=$((pass + 1))
    echo "ok   $label"
  else
    fail=$((fail + 1))
    echo "FAIL $label: want *$want, got '$got'"
  fi
}
assert_ledger "a session in a repository keeps its ledger in .work" "$TMP/repo" "/repo/.work/running-retros"
assert_ledger "a session outside a repository keeps its ledger in plugin data" "$TMP/plain" "/data/artifacts/running-retros"
# shellcheck disable=SC2016 # the stub expands in the child shell
assert_ledger "a host without git keeps the ledger in plugin data" "$TMP/plain" "/data/artifacts/running-retros" \
  'git() { return 127; };'

async_flag="$("$JQ" -r '.hooks.SessionStart[0].hooks[0].async // false' "$HOOK_DIR/hooks.json")"
if [[ "$async_flag" == "true" ]]; then
  pass=$((pass + 1))
  echo "ok   hooks.json registers SessionStart observer-catchup with async: true"
else
  fail=$((fail + 1))
  echo "FAIL hooks.json SessionStart async: want true, got '$async_flag'"
fi

catchup_out="$(env GIT_CEILING_DIRECTORIES="$TMP" CLAUDE_PLUGIN_OPTION_OBSERVER_ENABLED=true CLAUDE_CODE_SESSION_ATTENDED=1 \
  CLAUDE_CODE_ENTRYPOINT=cli CLAUDE_PLUGIN_DATA="$TMP/data" CLAUDE_PROJECT_DIR="$TMP/repo" \
  bash "$STUB/hooks/observer-catchup.sh" <<<'{"source":"startup","transcript_path":"/t.jsonl","session_id":"s-async"}')"
if [[ -z "$catchup_out" ]] || { [[ "$catchup_out" != *$'\n'* ]] && printf '%s' "$catchup_out" | "$JQ" -e 'type == "object"' >/dev/null 2>&1; }; then
  pass=$((pass + 1))
  echo "ok   observer-catchup stdout is empty or a single-line JSON object"
else
  fail=$((fail + 1))
  echo "FAIL observer-catchup stdout must be empty or a single-line JSON object, got: '$catchup_out'"
fi

echo "observer-catchup: $pass passed, $fail failed"
((fail == 0))
