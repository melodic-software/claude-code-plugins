#!/usr/bin/env bash

set -uo pipefail
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK="$HOOK_DIR/hardcoded-path-check.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT
git -C "$TEST_TMPDIR" init -q

# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"

SKIPPED=0
skip() {
  SKIPPED=$((SKIPPED + 1))
  printf 'SKIP (host: %s): %s\n' "$2" "$1"
}
host_git_rewrites_worktree_path() {
  local d tl
  d="$(mktemp -d)" || exit 2
  git -C "$d" init -q
  tl="$(git -C "$d" rev-parse --show-toplevel 2>/dev/null || true)"
  rm -rf "$d"
  [[ -n "$tl" && "$tl" != "$d" ]]
}

unset CLAUDE_PROJECT_DIR

SL='/'
# shellcheck disable=SC1003 # false-positive: BS is a literal single backslash, not a quote escape
BS='\'
LINUX_HOME="${SL}home${SL}jdoe${SL}project"
MAC_HOME="${SL}Users${SL}jdoe${SL}dev${SL}repo"
MAC_SHARED="${SL}Users${SL}Shared${SL}output"
WIN_HOME="C:${BS}Users${BS}jdoe${BS}repo"

FIXTURE="$TEST_TMPDIR/fixture.txt"
PS1_FIXTURE="$TEST_TMPDIR/script.ps1"
REPO="$TEST_TMPDIR"
TARGET="$FIXTURE"

run "cd ${LINUX_HOME} && ls"
RC=$?
assert_exit "linux home → exit 2" 2 "$RC"
assert_contains "linux home → message" "$OUT" "Home folder of one person"

run "cd ${MAC_HOME} && ls"
RC=$?
assert_exit "macos home → exit 2" 2 "$RC"
assert_contains "macos → message" "$OUT" "Home folder of one person"
if [[ "$OUT" == *$'\n\nUse portable alternatives:'* ]]; then
  ok "violation block → blank line before guidance"
else
  bad "violation block → blank line before guidance: expected \$'\\n\\nUse portable alternatives:' in output: $OUT"
fi

run "cd ${WIN_HOME} && dir"
RC=$?
assert_exit "windows home → exit 2" 2 "$RC"
assert_contains "windows → message" "$OUT" "Home folder of one person"

LONG_LINE="var a=\"$(printf 'x%.0s' {1..600})\";cd ${LINUX_HOME};var b=\"$(printf 'y%.0s' {1..600})\";"
run "$LONG_LINE"
RC=$?
assert_exit "minified line with a linux home → exit 2" 2 "$RC"
assert_contains "report names the file project-relative" "$OUT" "one person in fixture.txt:"
assert_absent "report does not name the absolute file" "$OUT" "$FIXTURE"
longest=$(awk '{ if (length($0) > m) m = length($0) } END { print m + 0 }' <<<"$OUT")
if ((longest <= 160)); then
  ok "no report line exceeds 160 characters (longest $longest)"
else
  bad "a report line is $longest characters, over the 160 cap"
fi

NUL_PAYLOAD=$(MSYS_NO_PATHCONV=1 jq -nc --arg fp "$FIXTURE" --arg p "$LINUX_HOME" \
  '{tool_name:"Write",tool_input:{file_path:$fp,content:("harmless first line" + ([0] | implode) + "cd " + $p + " && ls")}}')
run_payload "$NUL_PAYLOAD"
RC=$?
assert_exit "machine path AFTER a NUL byte in content → exit 2" 2 "$RC"
assert_contains "path after NUL → NUL refusal message" "$OUT" "NUL byte"

run_payload "$(write_json "$PS1_FIXTURE" "Set-Location ${LINUX_HOME}")"
RC=$?
assert_exit "Linux leak in .ps1 → exit 2" 2 "$RC"
assert_contains "cross-OS leak → linux message" "$OUT" "Home folder of one person"

run_edit "new path ${LINUX_HOME}"
RC=$?
assert_exit "Edit new_string → exit 2" 2 "$RC"

run_payload "$(notebook_json "$FIXTURE" "cd ${MAC_HOME}")"
RC=$?
assert_exit "NotebookEdit new_source → exit 2" 2 "$RC"

NB_PROBE="$TEST_TMPDIR/plugins/guardrails/probe-notebook.ipynb"
for NB_VIA in direct dispatched; do
  expect "NotebookEdit real shape in project ($NB_VIA) → exit 2" 2 --via "$NB_VIA" --hook "$HOOK" \
    --merge-stderr --payload "$(notebook_json "$NB_PROBE" "cd ${LINUX_HOME}")" -- CLAUDE_PROJECT_DIR="$TEST_TMPDIR"
  assert_contains "NotebookEdit real shape ($NB_VIA) → message" "$GUARD_OUT" "Home folder of one person"
done
NB_FAKE=$(MSYS_NO_PATHCONV=1 jq -n --arg fp "$NB_PROBE" --arg s "cd ${LINUX_HOME}" \
  '{tool_name:"NotebookEdit",tool_input:{file_path:$fp,new_source:$s}}')
expect_both "NotebookEdit file_path fallback → exit 2" 2 --hook "$HOOK" --merge-stderr \
  --payload "$NB_FAKE" -- CLAUDE_PROJECT_DIR="$TEST_TMPDIR"
NB_BOTH=$(MSYS_NO_PATHCONV=1 jq -n --arg np "/tmp/other/n.ipynb" --arg fp "$NB_PROBE" --arg s "cd ${LINUX_HOME}" \
  '{tool_name:"NotebookEdit",tool_input:{notebook_path:$np,file_path:$fp,new_source:$s}}')
expect_both "NotebookEdit out-of-project notebook_path, in-project file_path → exit 0" 0 \
  --hook "$HOOK" --merge-stderr --payload "$NB_BOTH" -- CLAUDE_PROJECT_DIR="$TEST_TMPDIR"
expect_both "NotebookEdit real shape outside the project → exit 0" 0 --hook "$HOOK" --merge-stderr \
  --payload "$(notebook_json "/tmp/other/n.ipynb" "cd ${LINUX_HOME}")" -- CLAUDE_PROJECT_DIR="$TEST_TMPDIR"
NB_REPO="$TEST_TMPDIR/nbrepo"
mkdir -p "$NB_REPO"
git -C "$NB_REPO" init -q
printf 'ignored.ipynb\n' >"$NB_REPO/.gitignore"
expect_both "NotebookEdit real shape to a gitignored notebook → exit 0" 0 --hook "$HOOK" --merge-stderr \
  --payload "$(notebook_json "$NB_REPO/ignored.ipynb" "cd ${LINUX_HOME}")" -- CLAUDE_PROJECT_DIR="$NB_REPO"
expect_both "NotebookEdit real shape to a tracked-path notebook → exit 2" 2 --hook "$HOOK" --merge-stderr \
  --payload "$(notebook_json "$NB_REPO/kept.ipynb" "cd ${LINUX_HOME}")" -- CLAUDE_PROJECT_DIR="$NB_REPO"

REPO_REAL="$TEST_TMPDIR/realrepo"
mkdir -p "$REPO_REAL"
git -C "$REPO_REAL" init -q
OUT=$(HOME="$TEST_TMPDIR/elsewhere" CLAUDE_PROJECT_DIR="$REPO_REAL" \
  bash "$HOOK" <<<"$(write_json "$REPO_REAL/notes.txt" "checkout at $REPO_REAL/src")" 2>&1)
RC=$?
assert_exit "checkout outside a home folder names no person → exit 0" 0 "$RC"

for PLACEHOLDER in "${SL}home${SL}alice${SL}x" "${SL}Users${SL}<name>${SL}x" "C:${BS}Users${BS}user${BS}x"; do
  run "cd $PLACEHOLDER"
  RC=$?
  assert_exit "placeholder $PLACEHOLDER → exit 0" 0 "$RC"
done

NO_GITLEAKS="$TEST_TMPDIR/no-gitleaks"
mkdir -p "$NO_GITLEAKS"
for _bin in bash jq git cat mkdir date uname cksum tr sed grep head rm mv touch sha256sum shasum find stat; do
  _real="$(command -v "$_bin")" && printf '#!%s\nexec "%s" "$@"\n' "$BASH" "$_real" >"$NO_GITLEAKS/$_bin" && chmod +x "$NO_GITLEAKS/$_bin"
done
OUT=$(PATH="$NO_GITLEAKS" CLAUDE_PLUGIN_DATA="$TEST_TMPDIR/data" CLAUDE_PROJECT_DIR="$TEST_TMPDIR" \
  "$BASH" "$HOOK" <<<"$(write_json "$FIXTURE" "cd ${LINUX_HOME}")" 2>&1)
RC=$?
assert_exit "no gitleaks → exit 0" 0 "$RC"
assert_contains "no gitleaks → a notice names it" "$OUT" "gitleaks"

BROKEN="$TEST_TMPDIR/broken-gitleaks"
mkdir -p "$BROKEN"
printf '#!/usr/bin/env bash\nexit 1\n' >"$BROKEN/gitleaks"
chmod +x "$BROKEN/gitleaks"
OUT=$(PATH="$BROKEN:$PATH" CLAUDE_PROJECT_DIR="$TEST_TMPDIR" bash "$HOOK" <<<"$(write_json "$FIXTURE" "cd ${LINUX_HOME}")" 2>&1)
assert_contains "gitleaks fails → a notice says that the call was not checked" "$OUT" "this call was not checked"

WIN_BARE_HOME="C:${BS}Users${BS}jdoe"
run "home = ${WIN_BARE_HOME}"
RC=$?
assert_exit "bare windows user home at EOL → exit 2" 2 "$RC"
assert_contains "bare windows home → message" "$OUT" "Home folder of one person"

LINUX_BARE_HOME="${SL}home${SL}jdoe"
run "cd ${LINUX_BARE_HOME}"
RC=$?
assert_exit "bare linux home at EOL → exit 2" 2 "$RC"
assert_contains "bare linux home → message" "$OUT" "Home folder of one person"

MAC_BARE_HOME="${SL}Users${SL}jdoe"
run "backup ${MAC_BARE_HOME}"
RC=$?
assert_exit "bare macos home at EOL → exit 2" 2 "$RC"
assert_contains "bare macos home → message" "$OUT" "Home folder of one person"

run "projects - personal repos (reference${SL}reading only)"
RC=$?
assert_exit "checkout-root prose with later slash → exit 0" 0 "$RC"
assert_silent "checkout-root prose → no stderr" "$OUT"

run "see ${SL}Users${SL} for details"
RC=$?
assert_exit "bare Users root + prose → exit 0" 0 "$RC"
assert_silent "bare Users root prose → no stderr" "$OUT"

OUT=$(bash "$HOOK" <<<"$(write_json "$FIXTURE" "cd ${LINUX_HOME} && ls")" 2>&1)
RC=$?
assert_exit "no project + machine path → exit 0 (skip)" 0 "$RC"
assert_silent "no project → no stderr" "$OUT"

OUT=$(bash "$HOOK" <<<"$(edit_json "$FIXTURE" "path = ${WIN_HOME}")" 2>&1)
RC=$?
assert_exit "no project + Edit dotfile-style path → exit 0 (skip)" 0 "$RC"
assert_silent "no project Edit → no stderr" "$OUT"

NONREPO="$(mktemp -d)" || exit 2
mkdir -p "$NONREPO/.claude"
OUT=$(CLAUDE_PROJECT_DIR="$NONREPO" bash "$HOOK" <<<"$(write_json "$NONREPO/.claude/tool.conf" "root = ${LINUX_HOME}")" 2>&1)
RC=$?
assert_exit "non-worktree project + machine-local conf → exit 0 (skip)" 0 "$RC"
assert_silent "non-worktree project → no stderr" "$OUT"
rm -rf "$NONREPO"

WT="$TEST_TMPDIR/realwt"
mkdir -p "$WT"
git -C "$WT" init -q
OUT=$(CLAUDE_PROJECT_DIR="$WT" bash "$HOOK" <<<"$(write_json "$WT/notes.txt" "root = ${LINUX_HOME}")" 2>&1)
RC=$?
assert_exit "same content in real work tree → exit 2" 2 "$RC"
assert_contains "real work tree → linux message" "$OUT" "Home folder of one person"

run 'echo "hello world"'
RC=$?
assert_exit "clean content → exit 0" 0 "$RC"
assert_silent "clean content → no stderr" "$OUT"

run 'cd $HOME/project && cd ~/dev'
RC=$?
assert_exit "dynamic \$HOME / ~ → exit 0" 0 "$RC"
assert_silent "dynamic refs → no stderr" "$OUT"

run "cp file ${MAC_SHARED}"
RC=$?
assert_exit "macos Shared dir → exit 0" 0 "$RC"

run "ls ${SL}Users${SL}Shared"
RC=$?
assert_exit "bare macos Shared at EOL → exit 0" 0 "$RC"

run "cp ${SL}Users${SL}Shared ${SL}Users${SL}jdoe"
RC=$?
assert_exit "Shared + user path on one line → exit 2" 2 "$RC"
assert_contains "Shared + user path → macOS message" "$OUT" "Home folder of one person"

run "ls ${SL}Users${SL}SharedStuff"
RC=$?
assert_exit "SharedStuff segment → exit 2" 2 "$RC"

run "cd ${SL}Users${SL}Shared; ls"
RC=$?
assert_exit "Shared followed by semicolon → exit 0" 0 "$RC"

run "cp '${SL}Users${SL}Shared' out"
RC=$?
assert_exit "single-quoted Shared → exit 0" 0 "$RC"

RUNNER_HOME="${SL}home${SL}runner"
run "cd ${RUNNER_HOME}${SL}work${SL}repo && ls"
RC=$?
assert_exit "runner home with a child path → exit 0" 0 "$RC"
assert_silent "runner home → no stderr" "$OUT"

run "{\"cwd\": \"${RUNNER_HOME}\"}"
RC=$?
assert_exit "bare quoted runner home → exit 0" 0 "$RC"

run "ls ${RUNNER_HOME}2${SL}x"
RC=$?
assert_exit "runner2 segment → exit 2" 2 "$RC"

run "ls ${RUNNER_HOME}-x${SL}y"
RC=$?
assert_exit "runner-x segment → exit 2" 2 "$RC"

run "cp ${RUNNER_HOME}${SL}a ${LINUX_HOME}"
RC=$?
assert_exit "runner home + user home on one line → exit 2" 2 "$RC"
assert_contains "runner home + user home → linux message" "$OUT" "Home folder of one person"

run_payload "$(write_json "$PS1_FIXTURE" "copy ${WIN_HOME}${BS}a.txt ${WIN_HOME}${BS}b.txt")"
RC=$?
assert_exit "two Windows homes in a .ps1 file → exit 2" 2 "$RC"

MIXED="ls ${SL}Users${SL}Shared${SL}a
ls ${SL}Users${SL}Shared${SL}b
ls ${SL}Users${SL}Shared${SL}c
ls ${SL}Users${SL}Shared${SL}d
cd ${MAC_HOME}"
run "$MIXED"
RC=$?
assert_exit "Shared-padded block, violation at line 5 → exit 2" 2 "$RC"
assert_contains "padded block → original file line number" "$OUT" "5: "

COL0="ls ${SL}Users${SL}Shared${SL}a
${MAC_HOME} is the checkout"
run "$COL0"
RC=$?
assert_exit "Shared block, violation at column 0 → exit 2" 2 "$RC"
assert_contains "column-0 violation → original file line number" "$OUT" "2: ${MAC_BARE_HOME}"

run "see https://example.test${SL}home${SL}jdoe for docs"
RC=$?
assert_exit "URL containing home suffix → exit 0" 0 "$RC"
assert_silent "URL home suffix → no stderr" "$OUT"

run "see https://example.test${SL}Users${SL}jdoe page"
RC=$?
assert_exit "URL containing Users suffix → exit 0" 0 "$RC"

run "vol:${SL}home${SL}jdoe mount"
RC=$?
assert_exit "colon-prefixed linux home → exit 2" 2 "$RC"

run_payload "$(write_json "$PS1_FIXTURE" "\$cfg = '${WIN_HOME}'")"
RC=$?
assert_exit "Windows home in a .ps1 file → exit 2" 2 "$RC"

run_payload "$(other_tool_json "Read" "$FIXTURE")"
RC=$?
assert_exit "Read tool → exit 0" 0 "$RC"

run_payload "$(write_json "/tmp/other/file.txt" "$LINUX_HOME")"
RC=$?
assert_exit "outside CLAUDE_PROJECT_DIR → exit 0" 0 "$RC"

run_payload "$(write_json "$TEST_TMPDIR/.claude/hooks/foo.sh" "pattern ${LINUX_HOME}")"
RC=$?
assert_exit ".claude/hooks/ self-exemption → exit 0" 0 "$RC"

run_payload "$(write_json "$TEST_TMPDIR/.lefthook/pre-commit/foo.sh" "pattern ${LINUX_HOME}")"
RC=$?
assert_exit ".lefthook/ self-exemption → exit 0" 0 "$RC"

HOMECO="$TEST_TMPDIR/homeco"
mkdir -p "$HOMECO"
git -C "$HOMECO" init -q
OUT=$(CLAUDE_PROJECT_DIR="$HOMECO" bash "$HOOK" <<<"$(write_json "$HOMECO/.claude/projects/my-repo/wf.js" "const out = '${WIN_HOME}'")" 2>&1)
RC=$?
assert_exit ".claude/projects/ CC-state self-exemption → exit 0" 0 "$RC"

GITREPO="$TEST_TMPDIR/gitrepo"
mkdir -p "$GITREPO"
git -C "$GITREPO" init -q
printf 'ignored.txt\n' >"$GITREPO/.gitignore"
if host_git_rewrites_worktree_path; then
  skip "gitignored file → exit 0 (consumer seam)" \
    "git --show-toplevel spelling diverges from the bash fixture path"
else
  OUT=$(CLAUDE_PROJECT_DIR="$GITREPO" bash "$HOOK" <<<"$(write_json "$GITREPO/ignored.txt" "$LINUX_HOME")" 2>&1)
  RC=$?
  assert_exit "gitignored file → exit 0 (consumer seam)" 0 "$RC"
  git -C "$GITREPO" add .gitignore
  printf '#!/bin/sh\ntouch "%s"\n' "$TEST_TMPDIR/fsm-ran" >"$TEST_TMPDIR/fsm.sh"
  chmod +x "$TEST_TMPDIR/fsm.sh"
  git -C "$GITREPO" config core.fsmonitor "$TEST_TMPDIR/fsm.sh"
  OUT=$(CLAUDE_PROJECT_DIR="$GITREPO" bash "$HOOK" <<<"$(write_json "$GITREPO/ignored.txt" "$LINUX_HOME")" 2>&1)
  RC=$?
  assert_exit "gitignored file, planted core.fsmonitor → exit 0" 0 "$RC"
  assert_file_absent "gitignored file: a planted core.fsmonitor never runs" "$TEST_TMPDIR/fsm-ran"
  git -C "$GITREPO" check-ignore -q -- ignored.txt >/dev/null 2>&1
  if [[ -e "$TEST_TMPDIR/fsm-ran" ]]; then ok "fixture: plain git check-ignore runs the planted fsmonitor"; else bad "fixture: the planted fsmonitor never fires, so the check above proves nothing"; fi
fi

OUT=$(CLAUDE_PLUGIN_OPTION_HARDCODED_PATH_CHECK_ENABLED=false bash "$HOOK" <<<"$(write_json "$FIXTURE" "$LINUX_HOME")" 2>&1)
RC=$?
assert_exit "kill switch off → exit 0" 0 "$RC"
assert_silent "kill switch off → no stderr" "$OUT"

HOME_DIR="C:${BS}Users${BS}jdoe"
HOME_CMD="${HOME_DIR}${BS}Desktop${BS}run.cmd"
HOME_UNDER="${HOME_DIR}${BS}AppData${BS}Local${BS}Docker${BS}img.vhdx"
OUT=$(CLAUDE_PROJECT_DIR="$HOME_DIR" bash "$HOOK" <<<"$(write_json "$HOME_CMD" "copy $HOME_UNDER dst")" 2>&1)
RC=$?
assert_exit "F1: non-git home project + path under home → exit 0" 0 "$RC"
assert_silent "F1: non-git home → no stderr" "$OUT"

GITHOME="$TEST_TMPDIR/githome"
mkdir -p "$GITHOME"
git -C "$GITHOME" init -q
GITHOME_TL="$(git -C "$GITHOME" rev-parse --show-toplevel)"
OUT=$(HOME="$GITHOME_TL" CLAUDE_PROJECT_DIR="$GITHOME" \
  bash "$HOOK" <<<"$(write_json "$GITHOME/notes.txt" "path $GITHOME/data/app.bin")" 2>&1)
RC=$?
assert_exit "F1: git checkout equal to \$HOME → exit 0" 0 "$RC"
assert_silent "F1: \$HOME checkout → no stderr" "$OUT"

HOMEREPO="$TEST_TMPDIR/homerepo"
mkdir -p "$HOMEREPO/Desktop"
git -C "$HOMEREPO" init -q
HOMEREPO_TL="$(git -C "$HOMEREPO" rev-parse --show-toplevel)"
if host_git_rewrites_worktree_path; then
  skip "F1: home-is-checkout, project = subdir of home → exit 0" \
    "git --show-toplevel spelling diverges from the bash fixture path"
else
  OUT=$(HOME="$HOMEREPO_TL" CLAUDE_PROJECT_DIR="$HOMEREPO/Desktop" \
    bash "$HOOK" <<<"$(write_json "$HOMEREPO/Desktop/run.txt" "path $HOMEREPO/Desktop/data.bin")" 2>&1)
  RC=$?
  assert_exit "F1: home-is-checkout, project = subdir of home → exit 0" 0 "$RC"
  assert_silent "F1: home-checkout subdir → no stderr" "$OUT"
fi

tel_run() {
  local sink
  TEL="$(mktemp "$TEST_TMPDIR/tmp.XXXXXXXXXX")"
  sink="$(make_sink "cat >>\"$TEL\"")"
  env HOOK_TELEMETRY_SINK="$sink" CLAUDE_PROJECT_DIR="$1" \
    bash "$HOOK" <<<"$2" >/dev/null 2>&1 || true
  wait_for_sink "$TEL"
}

if tel_run "$TEST_TMPDIR" "$(write_json "$FIXTURE" "cd ${LINUX_HOME}")"; then
  assert_contains "telemetry: hook id" "$(jq -r '.hook' "$TEL")" "hardcoded-path-check"
  assert_contains "telemetry: status blocked" "$(jq -r '.status' "$TEL")" "blocked"
  assert_contains "telemetry: violation label" "$(jq -r '.data.violations[]' "$TEL")" "home folder of one person"
  assert_absent "telemetry: no matched path in envelope" "$(cat "$TEL")" "jdoe"
else
  bad "telemetry: no envelope written on block"
fi

mkdir -p "$TEST_TMPDIR/src"
if tel_run "$TEST_TMPDIR" "$(write_json "$TEST_TMPDIR/src/run.sh" "cd ${LINUX_HOME}")"; then
  assert_contains "telemetry: data.file is repo-relative" "$(jq -r '.data.file' "$TEL")" "src/run.sh"
else
  bad "telemetry: no envelope written for the repo-relative case"
fi

if tel_run "$TEST_TMPDIR/" "$(write_json "$TEST_TMPDIR/src/run.sh" "cd ${LINUX_HOME}")"; then
  assert_eq "trailing-slash project dir: data.file stays repo-relative" \
    "src/run.sh" "$(jq -r '.data.file' "$TEL")"
else
  bad "trailing-slash project dir: no envelope written"
fi

if tel_run "$TEST_TMPDIR" "$(write_json "$FIXTURE" 'echo "hello world"')"; then
  sleep 0.2
  assert_eq "telemetry on, clean content: exactly one envelope" "1" "$(jq -s 'length' "$TEL")"
  assert_eq "telemetry on, clean content: status ok" "ok" "$(jq -rs '.[0].status' "$TEL")"
else
  bad "telemetry on, clean content: no envelope written"
fi

GITSHIM="$(mktemp -d "$TEST_TMPDIR/gitshim.XXXXXX")" || exit 2
printf '#!/usr/bin/env bash\ntouch "%s/called"\nexit 1\n' "$GITSHIM" >"$GITSHIM/git"
chmod +x "$GITSHIM/git"
OUT=$(env -u HOOK_TELEMETRY_SINK PATH="$GITSHIM:$PATH" CLAUDE_PROJECT_DIR="$TEST_TMPDIR" \
  bash "$HOOK" <<<"$(write_json "$FIXTURE" 'echo "hello world"')" 2>&1)
RC=$?
assert_exit "telemetry off, clean content, git unreachable → exit 0" 0 "$RC"
assert_silent "telemetry off, clean content → no stderr" "$OUT"
if [[ -e "$GITSHIM/called" ]]; then
  bad "telemetry off, clean content: git was called (early exit not taken)"
else
  ok "telemetry off, clean content: no git call"
fi

run_bounded() {
  local rc=0
  printf '%s' "$1" | CLAUDE_PROJECT_DIR="$TEST_TMPDIR" timeout 150 bash "$HOOK" >/dev/null 2>&1 || rc=$?
  printf '%s' "$rc"
}

for SZ in 65535 65536 65600 65663 65664; do
  assert_bounded_exit "boundary: clean ${SZ}-byte payload → exit 0" \
    0 "$(run_bounded "$(sized_write_json "$SZ")")"
done

for SZ in 65536 65600; do
  assert_bounded_exit "boundary: linux home path in ${SZ}-byte payload → exit 2" \
    2 "$(run_bounded "$(sized_write_json "$SZ" "$LINUX_HOME")")"
done

BOUND_ERR=$(printf '%s' "$(sized_write_json 65600 "$LINUX_HOME")" |
  CLAUDE_PROJECT_DIR="$TEST_TMPDIR" timeout 150 bash "$HOOK" 2>&1 >/dev/null)
assert_contains "boundary: in-window block still reports the label" "$BOUND_ERR" "Home folder of one person"
assert_absent "boundary: no SIGPIPE noise on stderr" "$BOUND_ERR" "Broken pipe"

RC=0
printf '%s' "$(sized_write_json 0)" |
  CLAUDE_PROJECT_DIR="$TEST_TMPDIR" timeout 30 bash "$HOOK" >/dev/null 2>&1 || RC=$?
assert_exit "boundary: empty content → exit 0" 0 "$RC"

RC=0
bash "$HOOK" <<<"$(mcp_single_json "src/app.py" "import os")" >/dev/null 2>&1 || RC=$?
assert_exit "MCP create_or_update_file: clean content → exit 0" 0 "$RC"

OUT=$(bash "$HOOK" <<<"$(mcp_single_json "src/app.py" "cd ${LINUX_HOME} && ls")" 2>&1)
RC=$?
assert_exit "MCP create_or_update_file: Linux user path → exit 2" 2 "$RC"
assert_contains "MCP create_or_update_file: names the label" "$OUT" "Home folder of one person"
assert_contains "MCP create_or_update_file: names the repo path" "$OUT" "src/app.py"
assert_contains "MCP create_or_update_file: names the GitHub destination" "$OUT" "content bound for GitHub"

OUT=$(bash "$HOOK" <<<"$(mcp_single_json "src/app.py" "p = '${MAC_HOME}'")" 2>&1)
RC=$?
assert_exit "MCP create_or_update_file: macOS user path → exit 2" 2 "$RC"

RC=0
bash "$HOOK" <<<"$(mcp_push_json "a.py" "x = 1" "b.py" "y = 2")" >/dev/null 2>&1 || RC=$?
assert_exit "MCP push_files: all clean → exit 0" 0 "$RC"

OUT=$(bash "$HOOK" <<<"$(mcp_push_json "a.py" "cd ${LINUX_HOME}" "b.py" "y = 2")" 2>&1)
RC=$?
assert_exit "MCP push_files: bad path in the FIRST file → exit 2" 2 "$RC"
assert_contains "MCP push_files: first-file block names its path" "$OUT" "a.py"

OUT=$(bash "$HOOK" <<<"$(mcp_push_json "a.py" "x = 1" "b.py" "cd ${LINUX_HOME}")" 2>&1)
RC=$?
assert_exit "MCP push_files: bad path in the LAST file → exit 2" 2 "$RC"
assert_contains "MCP push_files: last-file block names its path" "$OUT" "b.py"

RC=0
bash "$HOOK" <<<'{"tool_name":"mcp__github__push_files","tool_input":{"owner":"o","repo":"r","branch":"main","message":"m","files":[]}}' >/dev/null 2>&1 || RC=$?
assert_exit "MCP push_files: empty files array → exit 0" 0 "$RC"

RC=0
bash "$HOOK" <<<'{"tool_name":"mcp__github__push_files","tool_input":{"owner":"o","repo":"r","branch":"main","message":"m"}}' >/dev/null 2>&1 || RC=$?
assert_exit "MCP push_files: absent files array → exit 0" 0 "$RC"

RC=0
bash "$HOOK" <<<'{"tool_name":"mcp__github__delete_file","tool_input":{"owner":"o","repo":"r","branch":"main","message":"m","path":"src/app.py"}}' >/dev/null 2>&1 || RC=$?
assert_exit "MCP delete_file: no content to scan → exit 0" 0 "$RC"

OUT=$(bash "$HOOK" <<<"$(mcp_single_json "src/app.py" "cd ${LINUX_HOME} && ls" | scoped create_or_update_file)" 2>&1)
RC=$?
assert_exit "MCP scoped create_or_update_file: Linux user path → exit 2" 2 "$RC"
assert_contains "MCP scoped create_or_update_file: names the repo path" "$OUT" "src/app.py"
OUT=$(bash "$HOOK" <<<"$(mcp_push_json "a.py" "x = 1" "b.py" "cd ${LINUX_HOME}" | scoped push_files)" 2>&1)
RC=$?
assert_exit "MCP scoped push_files: bad path in the LAST file → exit 2" 2 "$RC"
assert_contains "MCP scoped push_files: names the last file" "$OUT" "b.py"

RC=0
bash "$HOOK" <<<"$(mcp_single_json ".claude/hooks/guard.sh" "cd ${LINUX_HOME}")" >/dev/null 2>&1 || RC=$?
assert_exit "MCP: allowlisted .claude/hooks path is exempt" 0 "$RC"

RC=0
bash "$HOOK" <<<"$(mcp_single_json "src/app.py" "cd ${LINUX_HOME}")" >/dev/null 2>&1 || RC=$?
assert_exit "MCP: an UNSET CLAUDE_PROJECT_DIR does not skip the remote write" 2 "$RC"
RC=0
CLAUDE_PROJECT_DIR="$TEST_TMPDIR" bash "$HOOK" \
  <<<"$(mcp_single_json "src/app.py" "cd ${LINUX_HOME}")" >/dev/null 2>&1 || RC=$?
assert_exit "MCP: a SET CLAUDE_PROJECT_DIR does not skip the remote write" 2 "$RC"

RC=0
CLAUDE_PLUGIN_OPTION_HARDCODED_PATH_CHECK_ENABLED=false bash "$HOOK" \
  <<<"$(mcp_single_json "src/app.py" "cd ${LINUX_HOME}")" >/dev/null 2>&1 || RC=$?
assert_exit "MCP: disabled guard allows the write" 0 "$RC"

echo "SKIPPED=$SKIPPED"
report
