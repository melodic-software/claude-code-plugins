#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=hook-lifecycle.sh
source "$LIB_DIR/hook-lifecycle.sh"
# shellcheck source=hook-test-sink.sh
source "$LIB_DIR/hook-test-sink.sh"

WORK="$(mktemp -d)" || exit 2
trap 'rm -rf "$WORK"' EXIT
WORK="$(cd -P "$WORK" && pwd)"

PASS=0
FAIL=0
ok() {
  PASS=$((PASS + 1))
  printf 'ok: %s\n' "$1"
}
fail() {
  FAIL=$((FAIL + 1))
  printf 'FAIL: %s\n' "$*" >&2
}

R="$WORK/repo"
mkdir -p "$R/src"
git -c init.defaultBranch=main init -q "$R"
printf 'echo hi\n' >"$R/src/app.sh"
git -C "$R" -c user.name=t -c user.email=t@example.invalid add src/app.sh
git -C "$R" -c user.name=t -c user.email=t@example.invalid commit -qm init

out=$(
  CLAUDE_PROJECT_DIR="$R" bash -c '
    source "$1/hook-lifecycle.sh"
    hook::begin --relative demo PostToolUse "*.sh"
    hook::finish --context "checked $FILE_REL" ok
  ' _ "$LIB_DIR" <<<"{\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"$R/src/app.sh\"}}"
)
if [[ "$out" == '{"hookSpecificOutput":{"hookEventName":"PostToolUse","additionalContext":"checked src/app.sh"}}' ]]; then
  ok "begin + finish processes payload and emits relative context"
else
  fail "begin + finish: $out"
fi

skip_out=$(
  CLAUDE_PROJECT_DIR="$R" bash -c '
    source "$1/hook-lifecycle.sh"
    hook::begin demo PostToolUse "*.py"
    echo "SHOULD_NOT_RUN"
  ' _ "$LIB_DIR" <<<"{\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"$R/src/app.sh\"}}"
)
if [[ -z "$skip_out" ]]; then
  ok "begin exits 0 cleanly when file does not match glob"
else
  fail "begin skip_out: $skip_out"
fi

BG_WORK="$WORK/bg"
mkdir -p "$BG_WORK"
BG_DRIVER="$BG_WORK/begin-driver.sh"
cat >"$BG_DRIVER" <<'BGEOF'
#!/usr/bin/env bash
set -uo pipefail
# shellcheck disable=SC1090
source "$BG_LIB"
if [[ -n "${BG_STUB_FILE:-}" ]]; then
  hook::read_file_path_to() { printf -v "$1" '%s' "$BG_STUB_FILE"; }
fi
[[ -z "${BG_OSTYPE:-}" ]] || OSTYPE="$BG_OSTYPE"
bg_fake_root() { printf -v "$1" '%s' "${BG_ROOT_VALUE:-}"; }
hook::begin "$@"
printf 'REACHED=1\nFILE=%s\nBASE=%s\nDIR=%s\nROOT=%s\nTOOL=%s\nREL=%s\nDEGRADED=%s\nSTART=%s\n' \
  "$FILE" "$FILE_BASE" "$FILE_DIR" "$REPO_ROOT" "$TOOL" "$FILE_REL" "$FILE_REL_DEGRADED" \
  "$(if [[ -n "$start" ]]; then printf 1; else printf 0; fi)"
BGEOF
chmod +x "$BG_DRIVER"

bg_env=()
bg_run() {
  local bg_payload="$1"
  shift
  printf '%s' "$bg_payload" |
    env BG_LIB="$LIB_DIR/hook-lifecycle.sh" ${bg_env[@]+"${bg_env[@]}"} \
      bash "$BG_DRIVER" "$@" 2>&1
}
bg_field() { printf '%s\n' "$1" | sed -n "s/^$2=//p" | head -1; }
bg_payload() { printf '{"session_id":"bg-1","tool_name":"%s","tool_input":{"file_path":"%s"}}' "${2:-Write}" "$1"; }

BG_REPO="$BG_WORK/consumer"
mkdir -p "$BG_REPO/sub"
(cd "$BG_REPO" && git init -q . && git config user.email t@e && git config user.name t) >/dev/null 2>&1
: >"$BG_REPO/sub/a.sh"
: >"$BG_REPO/sub/a.txt"
BG_OUTSIDE="$BG_WORK/outside"
mkdir -p "$BG_OUTSIDE"
: >"$BG_OUTSIDE/b.sh"

bg_env=(CLAUDE_PROJECT_DIR="$BG_REPO")
bg_out=$(bg_run "$(bg_payload "$BG_REPO/sub/a.sh")" sample PostToolUse '*.sh')
bg_rc=$?
if ((bg_rc == 0)) && [[ "$(bg_field "$bg_out" REACHED)" == "1" &&
"$(bg_field "$bg_out" FILE)" == "$BG_REPO/sub/a.sh" &&
"$(bg_field "$bg_out" BASE)" == "a.sh" &&
"$(bg_field "$bg_out" DIR)" == "$BG_REPO/sub" &&
"$(bg_field "$bg_out" START)" == "1" ]]; then
  ok "begin: matching edit yields FILE, FILE_BASE, FILE_DIR and start stamp"
else
  fail "begin happy path (rc=$bg_rc): $bg_out"
fi
bg_want_root=$(git -C "$BG_REPO/sub" rev-parse --show-toplevel)
bg_want_root="${bg_want_root//$'\r'/}"
if [[ "$(bg_field "$bg_out" ROOT)" == "$bg_want_root" ]]; then
  ok "begin: REPO_ROOT anchored at file, not process CWD"
else
  fail "begin repo root: $(bg_field "$bg_out" ROOT) want $bg_want_root"
fi
if [[ "$(bg_field "$bg_out" TOOL)" == "" && "$(bg_field "$bg_out" REL)" == "$BG_REPO/sub/a.sh" ]]; then
  ok "begin: sink unset -> TOOL empty and FILE_REL unresolved"
else
  fail "begin sink unset: TOOL=$(bg_field "$bg_out" TOOL) REL=$(bg_field "$bg_out" REL)"
fi

bg_env=(CLAUDE_PROJECT_DIR="$BG_REPO" HOOK_TELEMETRY_SINK="$BG_WORK/sink-does-not-run")
bg_sink_out=$(bg_run "$(bg_payload "$BG_REPO/sub/a.sh" Edit)" sample PostToolUse '*.sh')
if [[ "$(bg_field "$bg_sink_out" TOOL)" == "Edit" && "$(bg_field "$bg_sink_out" REL)" == "sub/a.sh" && "$(bg_field "$bg_sink_out" DEGRADED)" == "0" ]]; then
  ok "begin: sink wired -> TOOL parsed and FILE_REL made repo-relative"
else
  fail "begin sink wired: [$bg_sink_out]"
fi

bg_env=(CLAUDE_PROJECT_DIR="$BG_REPO" BG_ROOT_VALUE="$BG_WORK/elsewhere")
bg_deg_out=$(bg_run "$(bg_payload "$BG_REPO/sub/a.sh")" --relative --repo-root bg_fake_root sample PostToolUse '*.sh')
if [[ "$(bg_field "$bg_deg_out" REL)" == "a.sh" && "$(bg_field "$bg_deg_out" DEGRADED)" == "1" ]]; then
  ok "begin: --relative with unrelated root degrades FILE_REL and flags it"
else
  fail "begin degrade: [$bg_deg_out]"
fi

while IFS='|' read -r bg_label bg_path bg_want_dir bg_want_base bg_row_host; do
  [[ -n "$bg_label" ]] || continue
  bg_env=(CLAUDE_PROJECT_DIR="$BG_REPO" BG_STUB_FILE="$bg_path")
  case "$bg_row_host" in
    win) bg_env+=(BG_OSTYPE=msys) ;;
    posix) bg_env+=(BG_OSTYPE=linux-gnu) ;;
    *) ;;
  esac
  bg_row=$(bg_run "$(bg_payload "$BG_REPO/sub/a.sh")" sample PostToolUse)
  bg_got_dir="$(bg_field "$bg_row" DIR)"
  bg_got_base="$(bg_field "$bg_row" BASE)"
  if [[ "$bg_got_dir" == "$bg_want_dir" && "$bg_got_base" == "$bg_want_base" ]]; then
    ok "begin: $bg_label -> FILE_DIR '$bg_got_dir', FILE_BASE '$bg_got_base'"
  else
    fail "begin: $bg_label -> DIR '$bg_got_dir' (want '$bg_want_dir'), BASE '$bg_got_base' (want '$bg_want_base')"
  fi
done <<'BGTABLE'
a file under the filesystem root|/README.md|/|README.md|any
a bare relative name|README.md|.|README.md|any
a nested path|/a/b.md|/a|b.md|any
a deeper nested path|/a/b/c.md|/a/b|c.md|any
a file under a forward-slash drive root|C:/x.cs|C:/|x.cs|any
a forward-slash drive path|C:/a/b/x.cs|C:/a/b|x.cs|any
a Windows backslash path|C:\repo\x.md|C:\repo|x.md|win
a mixed-form path|/a/b\c.md|/a/b|c.md|win
a file under a backslash drive root|C:\x.cs|C:\|x.cs|win
a mixed path under a drive|C:/p\q\x.cs|C:/p\q|x.cs|win
a POSIX name holding a backslash|/a/b\c.md|/a|c.md|posix
BGTABLE
bg_env=(CLAUDE_PROJECT_DIR="$BG_REPO")

bg_out=$(bg_run '{"session_id":"bg-2","tool_name":"Write","tool_input":{}}' sample PostToolUse '*.sh')
if [[ "$(bg_field "$bg_out" REACHED)" != "1" ]]; then ok "begin: no file_path -> exit 0"; else fail "begin no file_path: $bg_out"; fi
bg_out=$(bg_run "$(bg_payload "$BG_OUTSIDE/b.sh")" sample PostToolUse '*.sh')
if [[ "$(bg_field "$bg_out" REACHED)" != "1" ]]; then ok "begin: out-of-project -> exit 0"; else fail "begin out-of-project: $bg_out"; fi

bg_win_file='C:\repo\.github\workflows\ci.yml'                                                                               # portability-ok: literal backslash path fixture
bg_win_payload='{"session_id":"bg-w","tool_name":"Write","tool_input":{"file_path":"C:\\repo\\.github\\workflows\\ci.yml"}}' # portability-ok: JSON escaped Windows path fixture
bg_env=(CLAUDE_PROJECT_DIR="$BG_REPO" BG_STUB_FILE="$bg_win_file")
bg_out=$(bg_run "$bg_win_payload" --no-membership sample PostToolUse '*/.github/workflows/*.yml')
bg_env=(CLAUDE_PROJECT_DIR="$BG_REPO")
if [[ "$(bg_field "$bg_out" REACHED)" == "1" ]]; then ok "begin: escaped Windows separator matches glob"; else fail "begin escaped sep: $bg_out"; fi

if command -v cygpath >/dev/null 2>&1; then
  bg_cwd_repo="$BG_WORK/cwd-repo" bg_file_repo="$BG_WORK/file-repo"
  mkdir -p "$bg_cwd_repo" "$bg_file_repo/tests/unit"
  git -C "$bg_cwd_repo" init -q . >/dev/null 2>&1
  git -C "$bg_file_repo" init -q . >/dev/null 2>&1
  : >"$bg_file_repo/tests/unit/x.cs"
  bg_want_root=$(git -C "$bg_file_repo" rev-parse --show-toplevel)
  bg_cwd_root=$(git -C "$bg_cwd_repo" rev-parse --show-toplevel)
  bg_bs_file=$(cygpath -w -- "$bg_file_repo/tests/unit/x.cs")
  bg_env=(CLAUDE_PROJECT_DIR="$bg_file_repo" BG_STUB_FILE="$bg_bs_file")
  bg_out=$(cd "$bg_cwd_repo" && bg_run "$(bg_payload "${bg_bs_file//\\/\\\\}")" --no-membership sample PostToolUse '*.cs')
  bg_env=(CLAUDE_PROJECT_DIR="$BG_REPO")
  bg_got_root="$(bg_field "$bg_out" ROOT)"
  if [[ -n "$bg_want_root" && "$bg_want_root" != "$bg_cwd_root" && "$bg_got_root" == "$bg_want_root" ]]; then
    ok "begin: backslash path resolves REPO_ROOT to file's repository"
  else
    fail "begin backslash REPO_ROOT: got '$bg_got_root', want '$bg_want_root'"
  fi
fi

bg_out=$(bg_run '{"session_id":"bg-3","tool_input":{"file_path":"/x/a.sh"' sample PostToolUse '*.sh')
if [[ "$(bg_field "$bg_out" REACHED)" != "1" && "$bg_out" == *"cut short"* ]]; then ok "begin: cut-short stdin -> exit 0"; else fail "begin cut-short: $bg_out"; fi

BG_NOJQ="$BG_WORK/nojq-bin"
mkdir -p "$BG_NOJQ"
for _cmd in mkdir find tr; do
  _real=$(type -P "$_cmd" 2>/dev/null) || continue
  printf '#!/bin/sh\nexec '\''%s'\'' "$@"\n' "${_real//\'/\'\\\'\'}" >"$BG_NOJQ/$_cmd"
  chmod +x "$BG_NOJQ/$_cmd"
done
BG_DATA="$BG_WORK/bg-data"
mkdir -p "$BG_DATA"
bg_run_nojq() {
  local bg_payload_txt="$1"
  shift
  printf '%s' "$bg_payload_txt" |
    BG_LIB="$LIB_DIR/hook-lifecycle.sh" PATH="$BG_NOJQ" HOOK_TELEMETRY_SINK="" \
      CLAUDE_PROJECT_DIR="$BG_REPO" CLAUDE_PLUGIN_DATA="$BG_DATA" \
      "$BASH" "$BG_DRIVER" "$@" 2>&1
}
bg_out=$(bg_run_nojq "$(bg_payload "$BG_REPO/sub/a.sh")" sample PostToolUse '*.sh')
if [[ "$bg_out" == *'"systemMessage"'* && "$(bg_field "$bg_out" REACHED)" != "1" ]]; then
  ok "begin: jq absent on matching edit -> skip notice, exit 0"
else
  fail "begin jq absent: $bg_out"
fi
rm -rf "$BG_DATA" && mkdir -p "$BG_DATA"
bg_out=$(bg_run_nojq "$(bg_payload "$BG_REPO/sub/a.txt")" sample PostToolUse '*.sh')
if [[ -z "$bg_out" ]]; then
  ok "begin: jq absent on non-matching edit -> silent"
else
  fail "begin jq absent non-matching: $bg_out"
fi

BG_SHIM="$BG_WORK/jq-shim"
mkdir -p "$BG_SHIM"
if real_jq=$(type -P jq 2>/dev/null); then
  printf '#!/usr/bin/env bash\nprintf "jq\\n" >>%q\nexec %q "$@"\n' "$BG_SHIM/log" "$real_jq" >"$BG_SHIM/jq"
  chmod +x "$BG_SHIM/jq"
  bg_jq_count() {
    : >"$BG_SHIM/log"
    bg_env=(CLAUDE_PROJECT_DIR="$BG_REPO" PATH="$BG_SHIM:$PATH")
    bg_run "$@" >/dev/null 2>&1
    local bg_n
    bg_n=$(grep -c . "$BG_SHIM/log" 2>/dev/null) || true
    printf '%s' "${bg_n:-0}"
  }
  bg_n_skip=$(bg_jq_count "$(bg_payload "$BG_REPO/sub/a.txt")" sample PostToolUse '*.sh')
  bg_n_run=$(bg_jq_count "$(bg_payload "$BG_REPO/sub/a.sh")" sample PostToolUse '*.sh')
  if ((bg_n_skip == 0 && bg_n_run <= bg_n_skip)); then
    ok "begin: jq census non-matching=0, matching=$bg_n_run"
  else
    fail "begin: jq census non-matching=$bg_n_skip, matching=$bg_n_run"
  fi
fi

FIN_WORK="$WORK/fin"
mkdir -p "$FIN_WORK"
# shellcheck disable=SC2016
FIN_PROG='
set -uo pipefail
source "$1"
source "$2"
start="${EPOCHREALTIME:-}"
TOOL=Write
FILE_REL="a.txt"
REPO_ROOT=""
HOOK_PLUGIN=fixture
HOOK_EVENT=PostToolUse
fin_target="$3"
fin_mode="$4"
shift 4
case "$fin_mode" in
armed) hook::rewrite_guard_begin "$fin_target" ;;
rewrote)
  hook::rewrite_guard_begin "$fin_target"
  printf "rewritten by the tool\n" >"$fin_target"
  ;;
unarmed) : ;;
esac
hook::finish "$@"
printf "REACHED PAST FINISH\n"
'
fin_rc=0 fin_leaked=0 fin_out=""
fin_arm() {
  local mode="$1" sink="$2" tel="$3"
  shift 3
  local scratch="$FIN_WORK/scratch.$RANDOM" target="$FIN_WORK/target.$RANDOM"
  mkdir -p "$scratch"
  printf 'original\n' >"$target"
  fin_out=$(
    TMPDIR="$scratch" TMP="$scratch" TEMP="$scratch" HOOK_TELEMETRY_SINK="$sink" \
      bash -c "$FIN_PROG" _ "$LIB_DIR/hook-lifecycle.sh" "$LIB_DIR/rewrite-guard.sh" \
      "$target" "$mode" "$@"
  )
  fin_rc=$?
  wait_for_sink "$tel" 750 || true
  fin_leaked=$(find "$scratch" -mindepth 1 2>/dev/null | wc -l | tr -cd '0-9')
  rm -rf "$scratch" "$target"
}
fin_check() {
  local label="$1" want_docs="$2" want_changed="$3" tel="$4" out="$fin_out" docs=0 got_changed
  [[ -n "$out" ]] && docs=$(printf '%s\n' "$out" | grep -c .)
  if ((fin_rc == 0 && docs == want_docs)) && { ((docs == 0)) || printf '%s' "$out" | jq -e . >/dev/null 2>&1; }; then
    ok "finish/$label: exit 0 with $want_docs JSON document(s)"
  else
    fail "finish/$label: rc=$fin_rc docs=$docs want=$want_docs out=[$out]"
  fi
  got_changed=$(jq -r 'if (.data | has("changed")) then (.data.changed | tostring) else "absent" end' "$tel" 2>/dev/null) || got_changed="unreadable"
  if [[ "$got_changed" == "$want_changed" ]]; then
    ok "finish/$label: data.changed=$want_changed"
  else
    fail "finish/$label: data.changed=$got_changed want=$want_changed"
  fi
  if [[ "${fin_leaked:-1}" == "0" ]]; then
    ok "finish/$label: snapshot released"
  else
    fail "finish/$label: leaked ${fin_leaked:-?} snapshot file(s)"
  fi
}

fin_tel="$FIN_WORK/tel.json"
fin_sink="$(make_sink "cat >\"$fin_tel\"")"

: >"$fin_tel"
fin_arm armed "$fin_sink" "$fin_tel" --disclose "fixture: reformatted a.txt." ok findings array '[]'
fin_check clean 0 false "$fin_tel"

: >"$fin_tel"
fin_arm rewrote "$fin_sink" "$fin_tel" --disclose "fixture: reformatted a.txt." ok findings array '[]'
fin_check clean-rewrote 1 true "$fin_tel"
if [[ "$(printf '%s' "$fin_out" | jq -r '.systemMessage // empty')" == "fixture: reformatted a.txt." ]] &&
  [[ -z "$(printf '%s' "$fin_out" | jq -r '.hookSpecificOutput.additionalContext // empty')" ]]; then
  ok "finish/clean-rewrote: disclosure on user channel alone"
else
  fail "finish/clean-rewrote: $fin_out"
fi

: >"$fin_tel"
fin_arm rewrote "$fin_sink" "$fin_tel" --context "fixture: a.txt has findings:" \
  --disclose "fixture: reformatted a.txt." ok findings array '["one","two"]'
fin_check findings 1 true "$fin_tel"
if [[ "$(printf '%s' "$fin_out" | jq -r '.hookSpecificOutput.additionalContext // empty')" == "fixture: a.txt has findings:" ]] &&
  [[ "$(printf '%s' "$fin_out" | jq -r '.systemMessage // empty')" == "fixture: reformatted a.txt." ]] &&
  [[ "$(jq -c '.data.findings' "$fin_tel" 2>/dev/null)" == '["one","two"]' ]]; then
  ok "finish/findings: both channels and envelope findings"
else
  fail "finish/findings: $fin_out"
fi

: >"$fin_tel"
fin_arm armed "$fin_sink" "$fin_tel" --disclose "fixture: reformatted a.txt." skipped findings array '[]'
fin_check consumer-ignored 0 false "$fin_tel"
if [[ "$(jq -r '.status' "$fin_tel" 2>/dev/null)" == "skipped" ]]; then
  ok "finish/consumer-ignored: status skipped"
else
  fail "finish/consumer-ignored: $(jq -r '.status' "$fin_tel" 2>/dev/null)"
fi

: >"$fin_tel"
fin_arm rewrote "$fin_sink" "$fin_tel" --context "fixture: tool broke:" \
  --disclose "fixture: reformatted a.txt." skipped findings array '[]'
fin_check tool-break 1 true "$fin_tel"
if [[ "$(printf '%s' "$fin_out" | jq -r '.systemMessage // empty')" == "fixture: reformatted a.txt." ]] &&
  [[ "$(jq -r '.status' "$fin_tel" 2>/dev/null)" == "skipped" ]]; then
  ok "finish/tool-break: disclosure survives break, status skipped"
else
  fail "finish/tool-break: $fin_out"
fi

: >"$fin_tel"
fin_arm unarmed "$fin_sink" "$fin_tel" skipped findings array '[]'
fin_check skipped 0 false "$fin_tel"

: >"$fin_tel"
fin_arm armed "$fin_sink" "$fin_tel" --changed true ok findings array '[]'
fin_check changed-override 0 true "$fin_tel"
: >"$fin_tel"
fin_arm unarmed "$fin_sink" "$fin_tel" --changed "" ok findings array '[]'
fin_check changed-unknown 0 absent "$fin_tel"

: >"$fin_tel"
fin_arm rewrote "$fin_sink" "$fin_tel" --context "ctx" --message "notice text" \
  --disclose "fixture: reformatted a.txt." ok findings array '[]'
fin_msg=$(printf '%s' "$fin_out" | jq -r '.systemMessage // empty')
fin_msg="${fin_msg//$'\r'/}"
if [[ "$fin_msg" == "fixture: reformatted a.txt."$'\n'"notice text" ]]; then
  ok "finish: caller message follows disclosure on user channel"
else
  fail "finish message compose: $(printf '%s' "$fin_out" | jq -c '.systemMessage')"
fi

: >"$fin_tel"
fin_arm unarmed "$fin_sink" "$fin_tel" --id other-id ok findings array '[]'
if [[ "$(jq -r '.hook' "$fin_tel" 2>/dev/null)" == "other-id" ]]; then
  ok "finish: --id overrides HOOK_PLUGIN"
else
  fail "finish --id: $(jq -r '.hook' "$fin_tel" 2>/dev/null)"
fi

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
((FAIL == 0))
