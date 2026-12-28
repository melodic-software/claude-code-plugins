# shellcheck shell=bash

unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_PREFIX GIT_OBJECT_DIRECTORY GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

unset CLAUDE_PLUGIN_DATA HOOK_TELEMETRY_SINK CLAUDE_CODE_ENTRYPOINT "${!GHX_@}"
export RUNNER_TEMP="${RUNNER_TEMP:-${TMPDIR:-/tmp}}"

# jq --binary: https://jqlang.org/manual/
jq_crlf_free() {
  [[ "${OSTYPE:-}" == msys* || "${OSTYPE:-}" == cygwin* || "${OSTYPE:-}" == win32* ]] || return 0
  type -P jq >/dev/null || return 0
  # shellcheck disable=SC2329 # false-positive: invoked by the suite that called jq_crlf_free
  jq() { command jq --binary "$@"; }
}

: "${PASS:=0}"
: "${FAIL:=0}"

ok() {
  echo "ok: $*"
  PASS=$((PASS + 1))
}
bad() {
  echo "FAIL: $*" >&2
  FAIL=$((FAIL + 1))
}

suite_shard_init() {
  local spec="${SUITE_SHARD:-1/1}"
  unset SUITE_SHARD
  if ! [[ "$spec" =~ ^([1-9][0-9]*)/([1-9][0-9]*)$ ]] || ((BASH_REMATCH[1] > BASH_REMATCH[2])); then
    echo "SUITE_SHARD must be I/N with 1 <= I <= N; got '$spec'" >&2
    exit 2
  fi
  SHARD_I="${BASH_REMATCH[1]}" SHARD_N="${BASH_REMATCH[2]}"
}
in_suite_shard() { (($1 % SHARD_N == SHARD_I % SHARD_N)); }

assert_eq() {
  if [[ "$3" == "$2" ]]; then ok "$1 ($3)"; else bad "$1: expected '$2', got '$3'"; fi
}
assert_exit() {
  if [[ "$3" == "$2" ]]; then
    ok "$1 (exit $3)"
  elif [[ -n "${4-}" ]]; then
    bad "$1: expected exit $2, got $3; guard stderr: $4"
  else
    bad "$1: expected exit $2, got $3"
  fi
}
assert_contains() {
  if [[ "$2" == *"$3"* ]]; then ok "$1"; else bad "$1: '$3' not in output: $2"; fi
}
assert_absent() {
  if [[ "$2" != *"$3"* ]]; then ok "$1"; else bad "$1: unexpected '$3' in output"; fi
}
assert_silent() {
  if [[ -z "$2" ]]; then ok "$1"; else bad "$1: expected empty output, got: $2"; fi
}
assert_file_absent() {
  if [[ ! -e "$2" ]]; then ok "$1"; else bad "$1: file exists: $2"; fi
}

assert_file_dir_seam() {
  local seam fp FILE FILE_DIR
  seam=$(sed -n '/^FILE_DIR="\${FILE%\/\*}"$/,/^REPO_ROOT=/{/^REPO_ROOT=/d;p}' "$1")
  assert_contains "file-dir seam: lifted from the hook" "$seam" 'FILE_DIR="${FILE%/*}"'
  for fp in /bar.md bar.md /a/b/bar.md; do
    # shellcheck disable=SC2034 # false-positive: read by the eval below
    FILE="$fp"
    FILE_DIR=""
    eval "$seam"
    assert_eq "file-dir seam: $fp anchors where dirname does" "$(dirname "$fp")" "$FILE_DIR"
  done
}

write_json() {
  MSYS_NO_PATHCONV=1 jq -n --arg fp "$1" --arg c "$2" \
    '{tool_name:"Write",tool_input:{file_path:$fp,content:$c}}'
}
edit_json() {
  MSYS_NO_PATHCONV=1 jq -n --arg fp "$1" --arg s "$2" \
    '{tool_name:"Edit",tool_input:{file_path:$fp,new_string:$s}}'
}
# NotebookEdit input: https://code.claude.com/docs/en/agent-sdk/python
notebook_json() {
  MSYS_NO_PATHCONV=1 jq -n --arg np "$1" --arg s "$2" \
    '{tool_name:"NotebookEdit",tool_input:{notebook_path:$np,new_source:$s}}'
}
other_tool_json() {
  MSYS_NO_PATHCONV=1 jq -n --arg t "$1" --arg fp "$2" \
    '{tool_name:$t,tool_input:{file_path:$fp}}'
}
command_json() {
  jq -n --arg cmd "$1" '{tool_name:"Bash",tool_input:{command:$cmd}}'
}
pwsh_command_json() {
  jq -n --arg cmd "$1" '{tool_name:"PowerShell",tool_input:{command:$cmd}}'
}
replall_json() {
  MSYS_NO_PATHCONV=1 jq -n --arg fp "$1" --arg s "$2" \
    '{tool_name:"Edit",tool_input:{file_path:$fp,new_string:$s,replace_all:true}}'
}
nul_payload() {
  jq -n --arg h "$1" --arg t "$2" \
    '{tool_name:"Bash",tool_input:{command:($h + ([0] | implode) + $t)}}'
}
size_filler() { head -c "$1" /dev/zero | tr '\0' b; }
sized_write_json() {
  local n="$1" tail="${2:-}"
  [[ -n "$tail" ]] && tail=" $tail"
  # shellcheck disable=SC2154 # false-positive: each test file sets FIXTURE
  printf '%s%s' "$(size_filler $((n - ${#tail})))" "$tail" |
    MSYS_NO_PATHCONV=1 jq -Rs --arg fp "$FIXTURE" \
      '{tool_name:"Write",tool_input:{file_path:$fp,content:.}}'
}
mcp_single_json() {
  jq -n --arg p "$1" --arg c "$2" \
    '{tool_name:"mcp__github__create_or_update_file",tool_input:{owner:"o",repo:"r",branch:"main",message:"m",path:$p,content:$c}}'
}
mcp_push_json() {
  local jq_args=() n=0
  while (($#)); do
    jq_args+=(--arg "p$n" "$1" --arg "c$n" "$2")
    shift 2
    n=$((n + 1))
  done
  local filter='{tool_name:"mcp__github__push_files",tool_input:{owner:"o",repo:"r",branch:"main",message:"m",files:['
  local i
  for ((i = 0; i < n; i++)); do
    ((i)) && filter+=','
    filter+='{path:$p'"$i"',content:$c'"$i"'}'
  done
  filter+=']}}'
  jq -n "${jq_args[@]}" "$filter"
}
# shellcheck disable=SC2034 # false-positive: read by the run-guards suites
COMPOUND_PAYLOAD='{"tool_name":"Bash","tool_input":{"command":"git status && echo ok"}}'
BENIGN_ROW=(--lib lib/powershell/ps-command.sh block-no-verify.sh block-dangerous-git.sh
  block-noncanonical-commit.sh block-convention-violation.sh block-windows-drive-tmp.sh
  block-exported-msys-pathconv.sh)
benign_row_xtrace() {
  PS4='+PID=$BASHPID ' bash -x "$1" "${BENIGN_ROW[@]}" <<<"$2" 2>&1 >/dev/null || true
}
xtrace_pid_count() { grep -o 'PID=[0-9]*' <<<"$1" | sort -u | wc -l | tr -d ' '; }
scoped() { jq --arg t "mcp__plugin_github_github__$1" '.tool_name = $t'; }
alias_chain() {
  local n="$1" terminal="$2" mode="${3:-same}" cmd="git" i
  for ((i = 1; i < n; i++)); do
    if [[ "$mode" == diverge ]]; then
      cmd+=" -c alias.a$i='a$((i + 1)) --x$i' -c alias.a$i.command='a$((i + 1)) --y$i'"
    else
      cmd+=" -c alias.a$i=a$((i + 1)) -c alias.a$i.command=a$((i + 1))"
    fi
  done
  printf '%s' "$cmd -c alias.a$n='$terminal' -c alias.a$n.command='$terminal' a1"
}

GUARDRAILS_HOOK_DIR="${BASH_SOURCE[0]%/*}"
: "${GUARD_DISPATCH:=$GUARDRAILS_HOOK_DIR/run-guards.sh}"
: "${GUARD_VIA:=direct}"
TOOL_PAYLOAD_FILTER="{tool_name:\$t,tool_input:{command:\$c}} + (if \$d == \"\" then {} else {cwd:\$d} end)"
GUARD_OUT=""
GUARD_ERR=""
GUARD_RC=0

guard_invoke() {
  local _gi_via="$GUARD_VIA" _gi_hook="${GUARD_UNDER_TEST:-}" _gi_tool=Bash
  local _gi_command="" _gi_cwd="" _gi_payload="" _gi_have_payload=0
  local _gi_chdir="" _gi_merge=0
  local -a _gi_envs=() _gi_also=() _gi_libs=()
  while (($#)); do
    case "$1" in
      --tool)
        _gi_tool="$2"
        shift 2
        ;;
      --command)
        _gi_command="$2"
        shift 2
        ;;
      --cwd)
        _gi_cwd="$2"
        shift 2
        ;;
      --payload)
        _gi_payload="$2"
        _gi_have_payload=1
        shift 2
        ;;
      --hook)
        _gi_hook="$2"
        shift 2
        ;;
      --also)
        _gi_also+=("$2")
        shift 2
        ;;
      --lib)
        _gi_libs+=(--lib "$2")
        shift 2
        ;;
      --via)
        _gi_via="$2"
        shift 2
        ;;
      --chdir)
        _gi_chdir="$2"
        shift 2
        ;;
      --merge-stderr)
        _gi_merge=1
        shift
        ;;
      --)
        shift
        _gi_envs=("$@")
        break
        ;;
      *)
        bad "guard_invoke: unknown option '$1'"
        GUARD_RC=64
        return 64
        ;;
    esac
  done
  if ((_gi_have_payload == 0)); then
    _gi_payload=$(MSYS_NO_PATHCONV=1 jq -n \
      --arg t "$_gi_tool" --arg c "$_gi_command" --arg d "$_gi_cwd" \
      "$TOOL_PAYLOAD_FILTER")
  fi
  local -a _gi_argv=()
  if ((${#_gi_envs[@]})); then _gi_argv=(env "${_gi_envs[@]}"); fi
  case "$_gi_via" in
    direct) _gi_argv+=(bash "$_gi_hook") ;;
    dispatched)
      _gi_argv+=(bash "$GUARD_DISPATCH" ${_gi_libs[@]+"${_gi_libs[@]}"} "$_gi_hook"
        ${_gi_also[@]+"${_gi_also[@]}"})
      ;;
    *)
      bad "guard_invoke: unknown --via '$_gi_via'"
      GUARD_RC=64
      return 64
      ;;
  esac
  local _gi_errf="${TEST_TMPDIR:?guard_invoke needs TEST_TMPDIR}/guard-invoke.err"
  GUARD_RC=0
  GUARD_ERR=""
  if ((_gi_merge)); then
    GUARD_OUT=$(cd "${_gi_chdir:-.}" && "${_gi_argv[@]}" <<<"$_gi_payload" 2>&1) || GUARD_RC=$?
  else
    GUARD_OUT=$(cd "${_gi_chdir:-.}" && "${_gi_argv[@]}" <<<"$_gi_payload" 2>"$_gi_errf") || GUARD_RC=$?
    GUARD_ERR=$(<"$_gi_errf")
  fi
  return "$GUARD_RC"
}

expect() {
  local label="$1" expected="$2"
  shift 2
  guard_invoke "$@"
  assert_exit "$label" "$expected" "$GUARD_RC" "$GUARD_ERR"
}

expect_command() {
  local label="$1" command="$2" expected="$3"
  shift 3
  expect "$label" "$expected" --command "$command" -- "$@"
}
expect_pwsh() {
  local label="$1" command="$2" expected="$3"
  shift 3
  expect "$label" "$expected" --tool PowerShell --command "$command" -- "$@"
}

expect_refusal() {
  local label="$1" reason="$2"
  shift 2
  expect "$label fails closed" 2 "$@"
  assert_eq "$label: the refusal says why" "$reason" "$GUARD_ERR"
  assert_eq "$label: nothing on stdout" "" "$GUARD_OUT"
}
assert_unreadable_fields_refused() {
  local payload="$1"
  shift
  expect_refusal "a payload whose fields jq cannot read" "BLOCKED: the hook payload could not be parsed." \
    --payload "$payload" "$@"
}
assert_payload_refusals() {
  assert_unreadable_fields_refused "$@"
  shift
  expect_refusal "a NUL byte in a harmless command" \
    "BLOCKED: the payload carries a NUL byte. Reissue the call without it." --payload "$(nul_payload ls ' -la')" "$@"
}

expect_both() {
  local label="$1" expected="$2"
  shift 2
  local _eb_tool=Bash _eb_command="" _eb_cwd="" _eb_have_payload=0 _eb_payload=""
  local -a _eb_args=()
  while (($#)); do
    case "$1" in
      --tool)
        _eb_tool="$2"
        shift 2
        ;;
      --command)
        _eb_command="$2"
        shift 2
        ;;
      --cwd)
        _eb_cwd="$2"
        shift 2
        ;;
      --payload)
        _eb_have_payload=1
        _eb_args+=("$1" "$2")
        shift 2
        ;;
      --hook | --also | --lib | --via | --chdir)
        _eb_args+=("$1" "$2")
        shift 2
        ;;
      --)
        _eb_args+=("$@")
        break
        ;;
      *)
        _eb_args+=("$1")
        shift
        ;;
    esac
  done
  if ((_eb_have_payload == 0)); then
    _eb_payload=$(MSYS_NO_PATHCONV=1 jq -n \
      --arg t "$_eb_tool" --arg c "$_eb_command" --arg d "$_eb_cwd" \
      "$TOOL_PAYLOAD_FILTER")
    _eb_args=(--payload "$_eb_payload" ${_eb_args[@]+"${_eb_args[@]}"})
  fi
  expect "$label (direct)" "$expected" --via direct ${_eb_args[@]+"${_eb_args[@]}"}
  expect "$label (dispatched)" "$expected" --via dispatched ${_eb_args[@]+"${_eb_args[@]}"}
}

nul_stderr() {
  guard_invoke --payload "$(nul_payload "$1" "$2")"
  printf '%s' "$GUARD_ERR"
  return "$GUARD_RC"
}

assert_bounded_exit() {
  if [[ "$3" == "124" ]]; then
    bad "$1: HUNG (exit 124 at the 150s bound) — here-string deadlock regression"
  elif [[ "$3" == "$2" ]]; then
    ok "$1 (exit $3)"
  else
    bad "$1: expected exit $2, got $3"
  fi
}

run_payload() {
  # shellcheck disable=SC2154 # false-positive: each test file sets HOOK/REPO
  guard_invoke --hook "${HOOK_OVERRIDE:-$HOOK}" --merge-stderr --payload "$1" \
    -- "CLAUDE_PROJECT_DIR=$REPO"
  # shellcheck disable=SC2034 # false-positive: OUT is read by the sourcing suite
  OUT="$GUARD_OUT"
  return "$GUARD_RC"
}
# shellcheck disable=SC2154 # false-positive: each test file sets TARGET
run() { run_payload "$(write_json "$TARGET" "$1")"; }
run_edit() { run_payload "$(edit_json "$TARGET" "$1")"; }

assert_run_helpers_propagate_exit() {
  local stub="${TEST_TMPDIR:?assert_run_helpers_propagate_exit needs TEST_TMPDIR}/rc-stub-hook.sh"
  local HOOK_OVERRIDE="$stub"
  printf '#!/usr/bin/env bash\nexit 3\n' >"$stub"
  run 'anything'
  assert_exit "run propagates a nonzero hook exit" 3 "$?"
  run_edit 'anything'
  assert_exit "run_edit propagates a nonzero hook exit" 3 "$?"
}

parity() {
  local label="$1" content="$2" expected="$3" needle="$4" payload via
  payload="$(write_json "$TARGET" "$content")"
  for via in direct dispatched; do
    guard_invoke --via "$via" --merge-stderr --payload "$payload" \
      -- "CLAUDE_PROJECT_DIR=$REPO"
    assert_exit "$label ($via)" "$expected" "$GUARD_RC"
    if [[ -n "$needle" ]]; then
      assert_contains "$label ($via): finding survives" "$GUARD_OUT" "$needle"
    else
      assert_silent "$label ($via): stays quiet" "$GUARD_OUT"
    fi
  done
}

make_sink() {
  local s
  s="$(mktemp "$TEST_TMPDIR/sink.XXXXXX")"
  printf '#!/usr/bin/env bash\n%s\n' "$1" >"$s"
  chmod +x "$s"
  printf '%s' "$s"
}

wait_for_sink() {
  local f="$1" tries="${2:-150}"
  while ((tries-- > 0)); do
    [[ -s "$f" ]] && return 0
    sleep 0.02
  done
  return 1
}

fix_edit() {
  local f="${FIX:?}/$1"
  shift
  jq "$@" "$f" >"$f.next" && mv "$f.next" "$f"
}

link_merge_guard() {
  local dir="$1" f omit
  shift
  local -a links=("$GUARDRAILS_HOOK_DIR"/hook-*.{sh,jq})
  for f in abort-boundary.sh merge-hold-labels.json yaml-subset.awk pr-verify-run.jq check-rollup.jq \
    merge-readiness-checks.jq merge-readiness.sh merge-readiness-target.sh merge-readiness-threads.sh \
    merge-readiness-binding.sh merge-guard-holds.sh gh.sh gh-reads.sh resolve-convention-home.sh merge-guard.sh; do
    for omit in "$@"; do [[ "$f" == "$omit" ]] && continue 2; done
    links+=("$GUARDRAILS_HOOK_DIR/$f")
  done
  mkdir -p "$dir"
  ln -sf "${links[@]}" "$dir/"
}

write_hide_jq() {
  printf '%s\n' \
    'command() { local a; for a in "$@"; do [[ "$a" == jq ]] && return 1; done; builtin command "$@"; }' \
    'jq() { return 127; }' >"$1"
}

bash_row_args() {
  jq -r '
    .hooks.PreToolUse[] | select(.matcher == "Bash|PowerShell") | .hooks[0]
    | if (.args | type) == "array" then
        .args | .[(map(endswith("/hooks/run-guards.sh")) | index(true)) + 1:][]
      elif (.command | test("^set -- ")) then
        .command | sub("^set -- "; "") | split(" ;")[0] | split(" ")[]
      else
        .command | split("run-guards.sh ") | .[1] | split(" ")[]
      end | select(. != "")' <"$GUARDRAILS_HOOK_DIR/hooks.json" | tr -d '\r'
}

report() {
  echo
  echo "PASS=$PASS FAIL=$FAIL"
  [[ $FAIL -eq 0 ]]
}
