#!/usr/bin/env bash
# test-scope: plugins/guardrails/*

set -uo pipefail
export CLAUDE_PLUGIN_OPTION_BLOCK_CD_PREFIX_ENABLED=true
export CLAUDE_PLUGIN_OPTION_BLOCK_CREDENTIAL_READ_ENABLED=true
export CLAUDE_PLUGIN_OPTION_BLOCK_MAIN_CHECKOUT_EDIT_ENABLED=true
export CLAUDE_PLUGIN_OPTION_BLOCK_REMOTE_EXEC_ENABLED=true
export CLAUDE_PLUGIN_OPTION_BLOCK_SEMICOLON_CHAIN_ENABLED=true
export CLAUDE_CODE_SESSION_ATTENDED=0

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_DIR="$(cd "$HOOK_DIR/.." && pwd)"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"

if ! command -v jq >/dev/null 2>&1; then
  echo "FAIL: jq is required for these tests" >&2
  exit 1
fi

MARKER='GUARDRAILS_TEST_FORCED_ABORT'
NOTICE='guard did not run (internal error, rc='
OUT=""
ERR=""
RC=0

inject_after() {
  local file="$1" regex="$2" line="$3" hits
  hits=$(awk -v re="$regex" '$0 ~ re { n++ } END { print n + 0 }' "$file")
  if [[ "$hits" != "1" ]]; then
    bad "inject_after: expected exactly one anchor /$regex/ in ${file##*/}, found $hits"
    return 1
  fi
  awk -v re="$regex" -v ins="$line" '{ print } $0 ~ re && !done { print ins; done = 1 }' \
    "$file" >"$file.injected" && mv "$file.injected" "$file"
}

feed_run() {
  printf '%s' "$1" >"$TEST_TMPDIR/payload"
  shift
  "$@" <"$TEST_TMPDIR/payload"
}

run_hook() {
  local -a envs=()
  while (($#)) && [[ "$1" != "--" ]]; do
    envs+=("$1")
    shift
  done
  shift
  local rc=0
  (
    cd "$TEST_TMPDIR" || exit 99
    export GIT_CEILING_DIRECTORIES="${TEST_TMPDIR%/*}"
    unset HOOK_TELEMETRY_SINK CLAUDE_PLUGIN_OPTION_DENY_ON_CRASH
    export CLAUDE_PROJECT_DIR=''
    ((${#envs[@]})) && export "${envs[@]}"
    "$@"
  ) >"$TEST_TMPDIR/out" 2>"$TEST_TMPDIR/err" || rc=$?
  OUT=$(cat "$TEST_TMPDIR/out")
  ERR=$(cat "$TEST_TMPDIR/err")
  RC=$rc
}

count_notices() {
  local n=0 line
  while IFS= read -r line; do
    [[ "$line" == *"$NOTICE"* ]] && n=$((n + 1))
  done < <(printf '%s\n' "$1")
  echo "$n"
}

json_field() {
  printf '%s' "$1" | jq -r "$2 // empty" 2>/dev/null
}

BASH_BENIGN=$(jq -nc '{hook_event_name:"PreToolUse",tool_name:"Bash",cwd:"/x",tool_input:{command:"git status --short"}}')
BASH_NO_VERIFY=$(jq -nc '{hook_event_name:"PreToolUse",tool_name:"Bash",cwd:"/x",tool_input:{command:"git commit --no-verify -m x"}}')
BASH_FORCE_PUSH=$(jq -nc '{hook_event_name:"PreToolUse",tool_name:"Bash",cwd:"/x",tool_input:{command:"git push --force origin main"}}')

declare -A EVENTS=()
REGISTERED=()
SOURCED_LIBS=(
  "hooks/hook-json.sh"
  "hooks/hook-path.sh"
  "hooks/hook-git.sh"
  "hooks/hook-shell-words.sh"
  "hooks/hook-bash-parse.sh"
  "hooks/hook-stdin.sh"
  "hooks/hook-file-path.sh"
  "hooks/hook-output.sh"
  "hooks/hook-telemetry.sh"
  "hooks/hook-git-parse.sh"
)
while IFS=$'\t' read -r ev cmd; do
  read -ra toks <<<"$cmd"
  skip=0
  for tok in "${toks[@]}"; do
    if ((skip == 2)); then
      skip=0
      continue
    fi
    if ((skip)); then
      skip=0
      [[ " ${SOURCED_LIBS[*]} " == *" $tok "* ]] || SOURCED_LIBS+=("$tok")
      continue
    fi
    if [[ "$tok" == "--lib" ]]; then
      skip=1
      continue
    fi
    if [[ "$tok" == "--bps-seed" ]]; then
      skip=2
      continue
    fi
    [[ "$tok" == *.sh ]] || continue
    name="${tok##*/}"
    if [[ -z "${EVENTS[$name]:-}" ]]; then
      REGISTERED+=("$name")
      EVENTS[$name]=" $ev "
    elif [[ "${EVENTS[$name]}" != *" $ev "* ]]; then
      EVENTS[$name]+="$ev "
    fi
  done
done < <(jq -r '.hooks | to_entries[] | .key as $ev | .value[] | .hooks[] | "\($ev)\t\(.command) \(((.args // []) | join(" ")))"' "$HOOK_DIR/hooks.json")

if ((${#REGISTERED[@]} >= 10)); then
  ok "hooks.json yields a registered set of ${#REGISTERED[@]} scripts"
else
  bad "hooks.json yielded only ${#REGISTERED[@]} scripts: ${REGISTERED[*]}"
fi
for name in "${REGISTERED[@]}"; do
  [[ -f "$HOOK_DIR/$name" ]] || bad "registered script missing from hooks/: $name"
done

exit_trap_hits() {
  grep -nE '^[^#]*(^|[;&|{(]|then|do|else)[[:space:]]*trap[[:space:]]' "$1" |
    grep -E '(^|[[:space:]])(EXIT|0)([[:space:];&|)]|$)' || true
}

assert_no_exit_trap() {
  local label="$1" file="$2" hits
  hits=$(exit_trap_hits "$file")
  if [[ -z "$hits" ]]; then
    ok "$label installs no EXIT trap of its own (the boundary stays in force)"
  else
    bad "$label installs its own EXIT trap, which replaces the abort boundary: ${hits//$'\n'/; }"
  fi
}

assert_exit_trap_detected() {
  local label="$1" file="$2" hits
  hits=$(exit_trap_hits "$file")
  if [[ -n "$hits" ]]; then
    ok "$label is detected as an EXIT trap"
  else
    bad "$label was not detected as an EXIT trap"
  fi
}

for name in "${REGISTERED[@]}"; do
  stem="${name%.sh}"
  if grep -qE '^(\[\[ -n "\$\{_GUARDRAILS_ABORT_BOUNDARY_LOADED:-\}" \]\] \|\| )?source "[$](_HOOK_SELF|_RG_DIR)/abort-boundary.sh"$' "$HOOK_DIR/$name"; then
    ok "$name sources abort-boundary.sh"
  else
    bad "$name does not source abort-boundary.sh"
  fi
  if grep -qE "^guard::abort_boundary ${stem} (\"\"|[A-Za-z]+) (open|closed)( [0-9]+)+\$" "$HOOK_DIR/$name"; then
    ok "$name installs the boundary under its own name with a declared posture"
  else
    bad "$name has no 'guard::abort_boundary $stem <event> <open|closed> <status>...' line"
  fi
  src_lines="$(grep -E '^(\[\[ -n "\$\{_RG_PRELOADED:-\}" \]\] \|\| )?source "[$](_HOOK_SELF|_RG_DIR)/hook-[a-z-]+\.sh"' "$HOOK_DIR/$name" || true)"
  if [[ -n "$src_lines" ]] &&
    ! grep -qvE '\|\| exit 70' <<<"$src_lines"; then
    ok "$name treats every failed hook-*.sh load as an abort"
  else
    bad "$name still falls through a failed hook-*.sh load"
  fi
  if grep -Fq "$MARKER" "$HOOK_DIR/$name"; then
    bad "shipped $name must not honor $MARKER"
  fi
  assert_no_exit_trap "$name" "$HOOK_DIR/$name"
done
for lib in "${SOURCED_LIBS[@]}"; do
  assert_no_exit_trap "$lib" "$PLUGIN_DIR/$lib"
done

installed=""
for f in "$HOOK_DIR"/*.sh; do
  [[ "$f" == *.test.sh ]] && continue
  installed+=$(awk '/^guard::abort_boundary [A-Za-z0-9_-]+ (PreToolUse|"") / { print $2 }' "$f")$'\n'
done
installed=$(printf '%s' "$installed" | grep . | LC_ALL=C sort -u)
known=$(bash -c 'source "$1/abort-boundary.sh" && printf "%s\n" $_GAB_GUARDS' _ "$HOOK_DIR" | LC_ALL=C sort -u)
assert_eq "deny_on_crash's guard list matches the PreToolUse boundary install lines" "$installed" "$known"
for name in "${REGISTERED[@]}"; do
  [[ "${EVENTS[$name]}" == *" PreToolUse "* ]] || continue
  [[ " ${known//$'\n'/ } " == *" ${name%.sh} "* ]] || bad "deny_on_crash cannot name registered hook ${name%.sh}"
done

TRAP_FIXTURE="$TEST_TMPDIR/trap-fixtures"
mkdir -p "$TRAP_FIXTURE"
printf 'if true; then trap cleanup EXIT; fi\n' >"$TRAP_FIXTURE/semicolon-if.sh"
printf 'trap cleanup EXIT; rm -f "$tmp"\n' >"$TRAP_FIXTURE/semicolon-seq.sh"
printf 'trap cleanup EXIT&\n' >"$TRAP_FIXTURE/ampersand.sh"
printf 'trap cleanup EXIT|true\n' >"$TRAP_FIXTURE/pipe.sh"
printf '(trap cleanup EXIT)\n' >"$TRAP_FIXTURE/paren.sh"
printf 'trap cleanup INT\n' >"$TRAP_FIXTURE/other-signal.sh"
assert_exit_trap_detected "semicolon-terminated trap in then-fi" \
  "$TRAP_FIXTURE/semicolon-if.sh"
assert_exit_trap_detected "semicolon-terminated trap before next command" \
  "$TRAP_FIXTURE/semicolon-seq.sh"
assert_exit_trap_detected "ampersand-terminated EXIT trap" \
  "$TRAP_FIXTURE/ampersand.sh"
assert_exit_trap_detected "pipe-terminated EXIT trap" \
  "$TRAP_FIXTURE/pipe.sh"
assert_exit_trap_detected "paren-terminated EXIT trap" \
  "$TRAP_FIXTURE/paren.sh"
assert_no_exit_trap "trap on INT only" "$TRAP_FIXTURE/other-signal.sh"

PV_EXIT='guard::payload_verdict "$jq_rc" || exit $(($? == 3 ? 0 : 2))'
verdict_unconsumed() {
  grep -nE '^[^#]*guard::payload_verdict[[:space:]]' "$1" | grep -vF "$PV_EXIT"
}
pv_callers=" "
for f in "$HOOK_DIR"/*.sh; do
  [[ "$f" == *.test.sh ]] && continue
  grep -qv '^[[:space:]]*#' < <(grep -F "$PV_EXIT" "$f") && pv_callers+="${f##*/} "
  hits=$(verdict_unconsumed "$f")
  if [[ -n "$hits" ]]; then
    bad "${f##*/} calls guard::payload_verdict without exiting on it: ${hits//$'\n'/; }"
  fi
done
for name in block-credential-read.sh block-exported-msys-pathconv.sh block-github-post-content.sh \
  block-no-verify.sh block-root-delete-target.sh block-windows-drive-tmp.sh; do
  if [[ "$pv_callers" == *" $name "* ]]; then
    ok "$name reads its payload through guard::payload_verdict"
  else
    bad "$name no longer calls guard::payload_verdict in the exit form"
  fi
done
printf '  guard::payload_verdict "$jq_rc"\n' >"$TRAP_FIXTURE/verdict-ignored.sh"
if [[ -n "$(verdict_unconsumed "$TRAP_FIXTURE/verdict-ignored.sh")" ]]; then
  ok "a guard::payload_verdict call with no exit is detected"
else
  bad "a guard::payload_verdict call with no exit was not detected"
fi

COPY="$TEST_TMPDIR/plugin"
cp -R "$PLUGIN_DIR" "$COPY"
for name in "${REGISTERED[@]}"; do
  [[ "$name" == run-guards.sh ]] && continue
  stem="${name%.sh}"
  inject_after "$COPY/hooks/$name" "^guard::abort_boundary ${stem} " \
    ": \"\${${MARKER}?forced abort}\"" || continue
  run_hook CLAUDE_PLUGIN_ROOT="$COPY" OSTYPE=msys CLAUDE_CODE_REMOTE=true -- feed_run "$BASH_BENIGN" bash "$COPY/hooks/$name"
  assert_exit "$stem: forced abort exits with the declared fail-open posture" 0 "$RC"
  assert_contains "$stem: stderr names the guard and the status" "$ERR" \
    "guardrails ${stem}: ${NOTICE}1); this call was not checked"
  assert_eq "$stem: exactly one notice line on stderr" 1 "$(count_notices "$ERR")"
  if printf '%s' "$OUT" | jq -e . >/dev/null 2>&1; then
    ok "$stem: stdout is one JSON document"
  else
    bad "$stem: stdout is not a JSON document: $OUT"
  fi
  assert_contains "$stem: systemMessage names the guard" \
    "$(json_field "$OUT" .systemMessage)" "guardrails ${stem}: ${NOTICE}"
  assert_eq "$stem: nothing on the model's channel" "" "$(json_field "$OUT" .hookSpecificOutput)"
done

MID="$TEST_TMPDIR/mid"
cp -R "$PLUGIN_DIR" "$MID"
inject_after "$MID/hooks/block-windows-drive-tmp.sh" 'source "[$]_HOOK_SELF/hook-json.sh"' \
  "hook::jq_fields() { : \"\${${MARKER}?forced abort in hook::jq_fields}\"; }"
run_hook CLAUDE_PLUGIN_ROOT="$MID" OSTYPE=msys -- \
  feed_run "$(write_json 'D:/tmp/x' 'body')" bash "$MID/hooks/block-windows-drive-tmp.sh"
assert_exit "block-windows-drive-tmp: helper failure after stdin fails open (declared posture)" 0 "$RC"
assert_contains "block-windows-drive-tmp: helper failure is named on stderr" "$ERR" \
  "guardrails block-windows-drive-tmp: ${NOTICE}1); this call was not checked"
assert_eq "block-windows-drive-tmp: helper failure tells the user only" "" \
  "$(json_field "$OUT" .hookSpecificOutput)"
run_hook OSTYPE=msys -- feed_run "$(write_json 'D:/tmp/x' 'body')" bash "$HOOK_DIR/block-windows-drive-tmp.sh"
assert_exit "block-windows-drive-tmp: shipped guard still denies D:/tmp" 2 "$RC"
assert_absent "block-windows-drive-tmp: a deny carries no abort notice" "$ERR$OUT" "$NOTICE"

inject_after "$MID/hooks/cli-flag-verify.sh" 'source "[$]_HOOK_SELF/hook-output.sh"' \
  "hook::require() { : \"\${${MARKER}?forced abort in hook::require}\"; }"
mkdir -p "$TEST_TMPDIR/data"
run_hook CLAUDE_PLUGIN_ROOT="$MID" CLAUDE_PLUGIN_DATA="$TEST_TMPDIR/data" -- \
  feed_run "$(write_json "$TEST_TMPDIR/notes.md" 'run git status')" bash "$MID/hooks/cli-flag-verify.sh"
assert_exit "cli-flag-verify: helper failure after stdin fails open (declared posture)" 0 "$RC"
assert_contains "cli-flag-verify: helper failure is named on stderr" "$ERR" \
  "guardrails cli-flag-verify: ${NOTICE}1); this call was not checked"
assert_eq "cli-flag-verify: helper failure tells the user only" "" \
  "$(json_field "$OUT" .hookSpecificOutput)"

DISPATCH="$HOOK_DIR/run-guards.sh"
ABORTING="$COPY/hooks/block-no-verify.sh"
run_hook -- feed_run "$BASH_FORCE_PUSH" bash "$DISPATCH" "$ABORTING" "$HOOK_DIR/block-dangerous-git.sh"
assert_exit "dispatched: sibling deny still wins the exit code beside an aborting guard" 2 "$RC"
assert_contains "dispatched: the abort notice is on stderr next to the deny" "$ERR" \
  "guardrails block-no-verify: ${NOTICE}"
assert_contains "dispatched: the sibling's deny reason is on stderr" "$ERR" "BLOCKED"

run_hook -- feed_run "$BASH_BENIGN" bash "$DISPATCH" "$ABORTING" "$HOOK_DIR/block-dangerous-git.sh"
assert_exit "dispatched: benign call with one aborting guard exits 0" 0 "$RC"
assert_contains "dispatched: benign call carries the notice as systemMessage" \
  "$(json_field "$OUT" .systemMessage)" "guardrails block-no-verify: ${NOTICE}"
assert_eq "dispatched: the notice stays off the model's channel" "" \
  "$(json_field "$OUT" .hookSpecificOutput)"

run_hook -- feed_run "$BASH_BENIGN" bash "$DISPATCH" "$ABORTING" "$COPY/hooks/block-dangerous-git.sh"
assert_exit "dispatched: two aborting guards exit 0" 0 "$RC"
assert_eq "dispatched: two notices merge into one document" 1 "$(printf '%s\n' "$OUT" | jq -c . 2>/dev/null | grep -c .)"
merged_sys=$(json_field "$OUT" .systemMessage)
assert_contains "dispatched: merged systemMessage names the first guard" "$merged_sys" "guardrails block-no-verify:"
assert_contains "dispatched: merged systemMessage names the second guard" "$merged_sys" "guardrails block-dangerous-git:"

EVENT_PROBE='printf "event=%s\n" "$_GAB_EVENT" >&2'
RG_EARLY="$TEST_TMPDIR/rg-early"
cp -R "$PLUGIN_DIR" "$RG_EARLY"
inject_after "$RG_EARLY/hooks/run-guards.sh" '^guard::abort_boundary run-guards ' ": \"\${${MARKER}?forced abort}\""
run_hook -- feed_run "$BASH_FORCE_PUSH" bash "$RG_EARLY/hooks/run-guards.sh" block-dangerous-git.sh
assert_exit "dispatcher abort before stdin fails open (declared posture)" 0 "$RC"
assert_contains "dispatcher abort before stdin names run-guards" "$ERR" "guardrails run-guards: ${NOTICE}1); this call was not checked"
assert_contains "dispatcher abort before stdin carries systemMessage" \
  "$(json_field "$OUT" .systemMessage)" "guardrails run-guards:"
assert_eq "dispatcher abort before stdin has no hookSpecificOutput (the notice is the user's only)" "" \
  "$(json_field "$OUT" .hookSpecificOutput)"

SKILL_FORCE_PUSH=$(jq -nc '{hook_event_name:"PreSkillShellCommand",tool_name:"Bash",cwd:"/x",tool_input:{command:"git push --force origin main"}}')
RG_LATE="$TEST_TMPDIR/rg-late"
cp -R "$PLUGIN_DIR" "$RG_LATE"
inject_after "$RG_LATE/hooks/run-guards.sh" '^RC=0$' ": \"\${${MARKER}?forced abort}\""
inject_after "$RG_LATE/hooks/run-guards.sh" '^RC=0$' "$EVENT_PROBE"
run_hook -- feed_run "$SKILL_FORCE_PUSH" bash "$RG_LATE/hooks/run-guards.sh" block-dangerous-git.sh
assert_exit "dispatcher abort after priming fails open (declared posture)" 0 "$RC"
assert_contains "dispatcher labels the event PreToolUse whatever the payload's hook_event_name says" "$ERR" "event=PreToolUse"
assert_eq "dispatcher abort after priming tells the user only" "" "$(json_field "$OUT" .hookSpecificOutput)"

TOOL_PROBE='printf "tool=%s\n" "${RUN_GUARDS_FIELD[.tool_name]-}" >&2'
RG_SHIFT="$TEST_TMPDIR/rg-shift"
cp -R "$PLUGIN_DIR" "$RG_SHIFT"
inject_after "$RG_SHIFT/hooks/run-guards.sh" '^PRIME_FILTERS=[(]$' "  '.tool_input.abort_boundary_test_probe'"
inject_after "$RG_SHIFT/hooks/run-guards.sh" '^RC=0$' ": \"\${${MARKER}?forced abort}\""
inject_after "$RG_SHIFT/hooks/run-guards.sh" '^RC=0$' "$TOOL_PROBE"
run_hook -- feed_run "$BASH_FORCE_PUSH" bash "$RG_SHIFT/hooks/run-guards.sh" block-dangerous-git.sh
assert_exit "dispatcher: a prime filter inserted ahead of .tool_name still fails open" 0 "$RC"
assert_contains "dispatcher: a prime filter inserted ahead of .tool_name still resolves the tool" \
  "$ERR" "tool=Bash"

printf '#!/usr/bin/env bash\nexit 3\n' >"$TEST_TMPDIR/three.sh"
run_hook -- feed_run "$BASH_BENIGN" bash "$DISPATCH" "$TEST_TMPDIR/three.sh"
assert_exit "dispatcher: a guard's deliberate 3 is aggregated, not reported as an abort" 3 "$RC"
assert_absent "dispatcher: released boundary emits no notice for the aggregated status" "$ERR$OUT" "$NOTICE"

run_hook -- feed_run "$BASH_NO_VERIFY" bash "$HOOK_DIR/block-no-verify.sh"
assert_exit "shipped block-no-verify still denies --no-verify" 2 "$RC"
assert_absent "a deny carries no abort notice" "$ERR$OUT" "$NOTICE"
assert_silent "a deny writes nothing to stdout" "$OUT"
run_hook -- feed_run "$BASH_BENIGN" bash "$HOOK_DIR/block-no-verify.sh"
assert_exit "shipped block-no-verify still allows a benign command" 0 "$RC"
assert_silent "an allow is silent" "$ERR$OUT"
run_hook CLAUDE_PLUGIN_OPTION_BLOCK_NO_VERIFY_ENABLED=false -- feed_run "$BASH_NO_VERIFY" bash "$HOOK_DIR/block-no-verify.sh"
assert_exit "kill switch exit 0 (hook::check_enabled) passes through" 0 "$RC"
assert_silent "kill switch exit is silent" "$ERR$OUT"
run_hook CLAUDE_PLUGIN_DATA="$TEST_TMPDIR/data" -- \
  feed_run "$(write_json "$TEST_TMPDIR/notes.md" 'plain prose')" bash "$HOOK_DIR/cli-flag-verify.sh"
assert_exit "shipped cli-flag-verify exits 0 on plain prose" 0 "$RC"
assert_absent "an advisory hook's normal run carries no abort notice" "$ERR$OUT" "$NOTICE"

for jq_status in 1 3; do
  SEAM="$TEST_TMPDIR/jq-status-$jq_status"
  cp -R "$PLUGIN_DIR" "$SEAM"
  for stem in block-credential-read block-exported-msys-pathconv block-github-post-content \
    block-no-verify block-root-delete-target block-windows-drive-tmp; do
    inject_after "$SEAM/hooks/$stem.sh" 'source "[$]_HOOK_SELF/hook-json.sh"' \
      "hook::jq_fields() { HOOK_JQ_FIELDS=(); HOOK_JQ_FIELDS_NUL=0; return $jq_status; }" || continue
    run_hook CLAUDE_PLUGIN_ROOT="$SEAM" OSTYPE=msys -- feed_run "$BASH_BENIGN" bash "$SEAM/hooks/$stem.sh"
    assert_exit "$stem: field read status $jq_status allows" 0 "$RC"
    assert_silent "$stem: field read status $jq_status is silent" "$ERR$OUT"
  done
done

DENY="$TEST_TMPDIR/deny"
cp -R "$PLUGIN_DIR" "$DENY"
DENY_BDG="$DENY/hooks/block-dangerous-git.sh"
inject_after "$DENY_BDG" '^block[(][)] [{]$' ": \"\${${MARKER}?forced abort on the block path}\""
DENY_OPT=CLAUDE_PLUGIN_OPTION_DENY_ON_CRASH
DENIED="guardrails block-dangerous-git: ${NOTICE}1); deny-on-crash: this tool call is denied"
ALLOWED="guardrails block-dangerous-git: ${NOTICE}1); this call was not checked"
deny_team_repo() {
  if ! {
    git init -q "$1" && mkdir -p "$1/docs/conventions" &&
      printf '%s\n' "$2" >"$1/docs/conventions/guardrails.yaml" &&
      git -C "$1" add docs/conventions/guardrails.yaml &&
      git -C "$1" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -q -m team &&
      git -C "$1" update-ref refs/remotes/origin/main HEAD &&
      git -C "$1" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
  }; then
    bad "fixture: could not build $1"
  fi
}
TEAM_DENY="$TEST_TMPDIR/team-deny"
TEAM_OTHER="$TEST_TMPDIR/team-other"
TEAM_BAD="$TEST_TMPDIR/team-bad"
TEAM_WT="$TEST_TMPDIR/team-worktree-only"
deny_team_repo "$TEAM_DENY" $'deny_on_crash:\n  - block-dangerous-git'
deny_team_repo "$TEAM_OTHER" 'deny_on_crash: [block-no-verify]'
deny_team_repo "$TEAM_BAD" 'deny_on_crash: [block-dangerous-git'
deny_team_repo "$TEAM_WT" 'fix_request_post: allow'
printf 'deny_on_crash: [block-dangerous-git]\n' >"$TEAM_WT/docs/conventions/guardrails.yaml"
TEAM_CFG_DENY="$TEST_TMPDIR/team-cfg-deny"
if ! {
  git init -q "$TEAM_CFG_DENY" && mkdir -p "$TEAM_CFG_DENY/config" &&
    printf 'deny_on_crash:\n  - block-dangerous-git\n' >"$TEAM_CFG_DENY/config/guardrails.yaml" &&
    git -C "$TEAM_CFG_DENY" add config/guardrails.yaml &&
    git -C "$TEAM_CFG_DENY" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -q -m team &&
    git -C "$TEAM_CFG_DENY" update-ref refs/remotes/origin/main HEAD &&
    git -C "$TEAM_CFG_DENY" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
}; then
  bad "fixture: could not build $TEAM_CFG_DENY"
fi
TEAM_PARTIAL_CFG="$TEST_TMPDIR/team-partial-cfg"
if ! {
  git init -q "$TEAM_PARTIAL_CFG" && mkdir -p "$TEAM_PARTIAL_CFG/config" "$TEAM_PARTIAL_CFG/docs/conventions" &&
    printf 'fix_request_post: allow\n' >"$TEAM_PARTIAL_CFG/config/guardrails.yaml" &&
    printf 'deny_on_crash:\n  - block-dangerous-git\n' >"$TEAM_PARTIAL_CFG/docs/conventions/guardrails.yaml" &&
    git -C "$TEAM_PARTIAL_CFG" add config/guardrails.yaml docs/conventions/guardrails.yaml &&
    git -C "$TEAM_PARTIAL_CFG" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -q -m team &&
    git -C "$TEAM_PARTIAL_CFG" update-ref refs/remotes/origin/main HEAD &&
    git -C "$TEAM_PARTIAL_CFG" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
}; then
  bad "fixture: could not build $TEAM_PARTIAL_CFG"
fi

deny_run() {
  local payload="$1"
  local -a launch=(bash "$DENY_BDG")
  shift
  [[ "$via" == direct ]] || launch=(bash "$DISPATCH" "$HOOK_DIR/block-no-verify.sh" "$DENY_BDG")
  run_hook "$@" -- feed_run "$payload" "${launch[@]}"
}
for via in direct dispatched; do
  deny_run "$BASH_FORCE_PUSH"
  assert_exit "$via: deny_on_crash unset: the abort allows" 0 "$RC"
  assert_contains "$via: deny_on_crash unset: the notice says the call was not checked" "$ERR" "$ALLOWED"
  assert_contains "$via: deny_on_crash unset: the user sees the notice" "$(json_field "$OUT" .systemMessage)" "$ALLOWED"

  deny_run "$BASH_FORCE_PUSH" "$DENY_OPT=block-dangerous-git"
  assert_exit "$via: option names the guard: the abort denies" 2 "$RC"
  assert_contains "$via: option names the guard: the notice says the call was denied" "$ERR" "$DENIED"
  assert_contains "$via: option names the guard: the notice says how to turn it off" "$ERR" \
    "remove block-dangerous-git from deny_on_crash in /plugin configure"
  assert_eq "$via: option names the guard: exactly one notice line" 1 "$(count_notices "$ERR")"

  deny_run "$BASH_FORCE_PUSH" "$DENY_OPT= block-no-verify , block-dangerous-git "
  assert_exit "$via: option lists the guard among others, spaced: the abort denies" 2 "$RC"

  deny_run "$BASH_FORCE_PUSH" "$DENY_OPT=block-no-verify"
  assert_exit "$via: option names another guard: the abort allows" 0 "$RC"
  assert_contains "$via: option names another guard: the notice is unchanged" "$ERR" "$ALLOWED"

  deny_run "$BASH_FORCE_PUSH" "$DENY_OPT=all,*,block-dangerous-gi,cli-flag-verify"
  assert_exit "$via: unknown names are never all: the abort allows" 0 "$RC"
  assert_contains "$via: unknown names, and a guard that gates no tool call, are reported" "$ERR" \
    "deny_on_crash names no guard that gates a tool call: all * block-dangerous-gi cli-flag-verify; ignored."
  assert_contains "$via: the report reaches the user" "$(json_field "$OUT" .systemMessage)" "block-dangerous-gi cli-flag-verify; ignored."

  deny_run "$BASH_FORCE_PUSH" "CLAUDE_PROJECT_DIR=$TEAM_DENY"
  assert_exit "$via: team file names the guard: the abort denies" 2 "$RC"
  assert_contains "$via: team file names the guard: the notice names the file" "$ERR" \
    "denied because deny_on_crash in docs/conventions/guardrails.yaml names this guard"
  deny_run "$BASH_FORCE_PUSH" "CLAUDE_PROJECT_DIR=$TEAM_CFG_DENY"
  assert_exit "$via: config/guardrails.yaml names the guard: the abort denies" 2 "$RC"
  assert_contains "$via: config/guardrails.yaml names the guard: the notice names config/guardrails.yaml" "$ERR" \
    "denied because deny_on_crash in config/guardrails.yaml names this guard"
  deny_run "$BASH_FORCE_PUSH" "CLAUDE_PROJECT_DIR=$TEAM_PARTIAL_CFG"
  assert_exit "$via: partial config/guardrails.yaml still honors docs/conventions deny_on_crash" 2 "$RC"
  assert_contains "$via: partial config/guardrails.yaml cites docs/conventions/guardrails.yaml" "$ERR" \
    "denied because deny_on_crash in docs/conventions/guardrails.yaml names this guard"
  deny_run "$BASH_FORCE_PUSH" "CLAUDE_PROJECT_DIR=$TEAM_OTHER"
  assert_exit "$via: team file names another guard: the abort allows" 0 "$RC"
  deny_run "$BASH_FORCE_PUSH" "CLAUDE_PROJECT_DIR=$TEAM_WT"
  assert_exit "$via: a team file only in the working tree does not count" 0 "$RC"
  deny_run "$BASH_FORCE_PUSH" "CLAUDE_PROJECT_DIR=$TEAM_BAD"
  assert_exit "$via: a team file that does not parse keeps the abort an allow" 0 "$RC"
  assert_contains "$via: a team file that does not parse says so" "$ERR" "does not parse"
  deny_run "$BASH_FORCE_PUSH" "CLAUDE_PROJECT_DIR=$TEAM_OTHER" "$DENY_OPT=block-dangerous-git"
  assert_exit "$via: either layer naming the guard denies" 2 "$RC"
  deny_run "$BASH_FORCE_PUSH" "CLAUDE_PROJECT_DIR=$TEAM_DENY" "$DENY_OPT=block-dangerous-git"
  assert_exit "$via: both layers name the guard: the abort denies" 2 "$RC"
  assert_contains "$via: both layers name the guard: the notice cites both" "$ERR" \
    "denied because the deny_on_crash option and deny_on_crash in docs/conventions/guardrails.yaml both name this guard"
  assert_contains "$via: both layers name the guard: the notice says to remove it from both" "$ERR" \
    "remove block-dangerous-git from deny_on_crash in /plugin configure and from deny_on_crash in docs/conventions/guardrails.yaml on the default branch"
  assert_eq "$via: both layers name the guard: exactly one notice line" 1 "$(count_notices "$ERR")"

  deny_run "$BASH_BENIGN" "$DENY_OPT=block-dangerous-git"
  assert_exit "$via: option set, no abort: the call is allowed" 0 "$RC"
  assert_silent "$via: option set, no abort: nothing is written" "$ERR$OUT"
done

run_hook "$DENY_OPT=block-dangerous-git,nope" -- feed_run "$BASH_FORCE_PUSH" bash "$DISPATCH" "$ABORTING" "$DENY_BDG"
assert_exit "dispatched: a named aborting guard denies beside an unnamed one" 2 "$RC"
assert_contains "dispatched: the named guard's notice says denied" "$ERR" "$DENIED"
assert_contains "dispatched: the unnamed guard's notice says not checked" "$ERR" \
  "guardrails block-no-verify: ${NOTICE}1); this call was not checked"
assert_eq "dispatched: an unknown name is reported once" 1 \
  "$(grep -c 'deny_on_crash names no guard that gates a tool call: nope' <<<"$ERR")"

stub() {
  local name="$1"
  shift
  {
    printf '#!/usr/bin/env bash\nset -uo pipefail\nsource "%s/abort-boundary.sh"\n' "$HOOK_DIR"
    printf '%s\n' "$@"
  } >"$TEST_TMPDIR/$name"
}
run_stub() {
  stub "$@"
  run_hook -- bash "$TEST_TMPDIR/$1"
}
for code in 0 2; do
  run_stub "pass$code.sh" 'guard::abort_boundary stub-pass PreToolUse open 0 2' "exit $code"
  assert_exit "chosen status $code passes through unchanged" "$code" "$RC"
  assert_silent "chosen status $code produces no output" "$ERR$OUT"
done
for code in 1 3 70 127; do
  run_stub "conv$code.sh" 'guard::abort_boundary stub-conv PreToolUse open 0 2' "exit $code"
  assert_exit "unchosen status $code becomes the open posture (0)" 0 "$RC"
  assert_contains "unchosen status $code is named" "$ERR" "guardrails stub-conv: ${NOTICE}${code}); this call was not checked"
done
run_stub "closed.sh" 'guard::abort_boundary stub-closed PreToolUse closed 0 2' 'exit 3'
assert_exit "closed posture turns an abort into a block (2)" 2 "$RC"
assert_contains "closed posture names itself on stderr" "$ERR" "guardrails stub-closed: ${NOTICE}3); fail-closed"
assert_silent "closed posture writes no stdout document (stdout is not read on exit 2)" "$OUT"
run_stub "closed-pass.sh" 'guard::abort_boundary stub-closed PreToolUse closed 0 2' 'exit 0'
assert_exit "closed posture still passes a chosen 0 through" 0 "$RC"
assert_silent "closed posture chosen 0 is silent" "$ERR$OUT"
run_stub "released.sh" 'guard::abort_boundary stub-rel PreToolUse open 0 2' 'guard::abort_boundary_release' 'exit 3'
assert_exit "released boundary lets 3 through" 3 "$RC"
assert_silent "released boundary is silent" "$ERR$OUT"
run_stub "noevent.sh" 'guard::abort_boundary stub-noev "" open 0' 'exit 1'
assert_exit "empty event: still the open posture" 0 "$RC"
assert_eq "empty event: systemMessage only" "" "$(json_field "$OUT" .hookSpecificOutput)"
assert_contains "empty event: systemMessage present" "$(json_field "$OUT" .systemMessage)" "guardrails stub-noev:"
run_stub "badposture.sh" 'guard::abort_boundary stub-bad PreToolUse maybe 0 2' 'exit 1'
assert_exit "unknown posture word falls back to open" 0 "$RC"
assert_contains "unknown posture word is named at install" "$ERR" "posture maybe is not open or closed; using open"
run_stub "quote.sh" 'guard::abort_boundary "stub-\"q\"" PreToolUse open 0' 'exit 1'
if printf '%s' "$OUT" | jq -e . >/dev/null 2>&1; then
  ok "a quote in the hook name is escaped into valid JSON"
else
  bad "a quote in the hook name broke the document: $OUT"
fi
run_stub "unbound.sh" 'guard::abort_boundary stub-unbound PreToolUse open 0 2' ': "$STUB_UNBOUND_VARIABLE"' 'exit 0'
assert_exit "set -u abort in a stub fails open" 0 "$RC"
assert_contains "set -u abort in a stub is named with rc=1" "$ERR" "guardrails stub-unbound: ${NOTICE}1); this call was not checked"

verdict_case() {
  run_stub "verdict.sh" "HOOK_JQ_FIELDS_NUL=$3" "guard::payload_verdict $2" 'exit $?'
  assert_exit "payload_verdict: $1" "$4" "$RC"
  assert_eq "payload_verdict: $1, stderr" "$5" "$ERR"
  assert_silent "payload_verdict: $1, stdout" "$OUT"
}
verdict_case "a clean read goes on" 0 0 0 ""
verdict_case "a NUL byte refuses" 0 1 2 "BLOCKED: the payload carries a NUL byte. Reissue the call without it."
verdict_case "an unparsable payload refuses" 2 0 2 "BLOCKED: the hook payload could not be parsed."
verdict_case "an unparsable payload refuses before the NUL flag" 2 1 2 "BLOCKED: the hook payload could not be parsed."
verdict_case "a missing jq (status 1) lets the call through" 1 0 3 ""
verdict_case "any other status lets the call through" 5 1 3 ""

run_stub "reenter-unbound.sh" 'guard::abort_boundary stub-reenter PreToolUse open 0 2' \
  'guard::_abort_json_escape_to() { : "${STUB_HANDLER_BODY_FAILURE?handler body failure}"; }' \
  'exit 3'
assert_eq "handler body failure (unbound): exactly one notice line" 1 "$(count_notices "$ERR")"
assert_contains "handler body failure (unbound): bash's own error follows the notice" "$ERR" "handler body failure"
assert_exit "handler body failure (unbound): the pending status ends the process, no loop, no fail-open" 3 "$RC"
assert_silent "handler body failure (unbound): no half-built document on stdout" "$OUT"
run_stub "reenter-exit.sh" 'guard::abort_boundary stub-reenter PreToolUse open 0 2' \
  'guard::_abort_json_escape_to() { exit 99; }' \
  'exit 3'
assert_eq "handler body exit: exactly one notice line" 1 "$(count_notices "$ERR")"
assert_exit "handler body exit: that exit is final" 99 "$RC"

TEL_OUT="$TEST_TMPDIR/form-tel.jsonl"
TEL_SINK="$TEST_TMPDIR/form-tel-sink.sh"
cat >"$TEL_SINK" <<EOF
#!/usr/bin/env bash
cat >>"$TEL_OUT"
EOF
chmod +x "$TEL_SINK"

rm -f "$TEL_OUT"
(
  cd "$TEST_TMPDIR" || exit 99
  export CLAUDE_PROJECT_DIR="$TEST_TMPDIR" HOOK_TELEMETRY_SINK="$TEL_SINK"
  # shellcheck source=abort-boundary.sh
  source "$HOOK_DIR/abort-boundary.sh"
  # shellcheck source=hook-json.sh
  source "$HOOK_DIR/hook-json.sh"
  # shellcheck source=hook-telemetry.sh
  source "$HOOK_DIR/hook-telemetry.sh"
  TOOL_NAME=Bash
  start="${EPOCHREALTIME:-1000.000000}"
  guard::emit_form_tel block-github-post-content blocked gh-comment check secret
  wait
)
assert_eq "emit_form_tel: writes one telemetry record when enabled" 1 "$(wc -l <"$TEL_OUT" 2>/dev/null || echo 0)"
assert_eq "emit_form_tel: hook name preserved" "block-github-post-content" "$(jq -r '.hook // empty' "$TEL_OUT")"
assert_eq "emit_form_tel: hook_event preserved" "PreToolUse" "$(jq -r '.hook_event // empty' "$TEL_OUT")"
assert_eq "emit_form_tel: status preserved" "blocked" "$(jq -r '.status // empty' "$TEL_OUT")"
assert_eq "emit_form_tel: tool preserved" "Bash" "$(jq -r '.data.tool // empty' "$TEL_OUT")"
assert_eq "emit_form_tel: form preserved" "gh-comment" "$(jq -r '.data.form // empty' "$TEL_OUT")"
assert_eq "emit_form_tel: extra check field preserved" "secret" "$(jq -r '.data.check // empty' "$TEL_OUT")"
assert_eq "emit_form_tel: subject field omitted" "false" "$(jq -r '.data | has("subject")' "$TEL_OUT")"

rm -f "$TEL_OUT"
(
  cd "$TEST_TMPDIR" || exit 99
  export CLAUDE_PROJECT_DIR="$TEST_TMPDIR" HOOK_TELEMETRY_SINK=""
  # shellcheck source=abort-boundary.sh
  source "$HOOK_DIR/abort-boundary.sh"
  # shellcheck source=hook-json.sh
  source "$HOOK_DIR/hook-json.sh"
  # shellcheck source=hook-telemetry.sh
  source "$HOOK_DIR/hook-telemetry.sh"
  TOOL_NAME=Bash
  start="${EPOCHREALTIME:-1000.000000}"
  guard::emit_form_tel block-body-format-violation blocked gh-pr-create
  wait
)
assert_eq "emit_form_tel: writes nothing when telemetry is off" "0" "$([[ -f "$TEL_OUT" ]] && wc -l <"$TEL_OUT" || echo 0)"

rm -f "$TEL_OUT"
(
  cd "$TEST_TMPDIR" || exit 99
  export CLAUDE_PROJECT_DIR="$TEST_TMPDIR" HOOK_TELEMETRY_SINK="$TEL_SINK"
  # shellcheck source=abort-boundary.sh
  source "$HOOK_DIR/abort-boundary.sh"
  # shellcheck source=hook-json.sh
  source "$HOOK_DIR/hook-json.sh"
  # shellcheck source=hook-telemetry.sh
  source "$HOOK_DIR/hook-telemetry.sh"
  TOOL_NAME=Bash
  start=""
  guard::emit_form_tel block-body-format-violation blocked gh-pr-create
  wait
)
assert_eq "emit_form_tel: writes nothing when start is empty" "0" "$([[ -f "$TEL_OUT" ]] && wc -l <"$TEL_OUT" || echo 0)"

report
