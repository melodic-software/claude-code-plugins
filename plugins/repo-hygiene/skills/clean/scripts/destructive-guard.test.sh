#!/usr/bin/env bash
# test-scope: plugins/repo-hygiene/skills/clean/SKILL.md
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/destructive-guard.sh"

FAILED=0
CASE_NUM=0

# shellcheck source=lib/test-helpers.sh
source "$SCRIPT_DIR/lib/test-helpers.sh"

# shellcheck source=lib/run-marker.sh
source "$SCRIPT_DIR/lib/run-marker.sh"

TEST_ROOT="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_ROOT"' EXIT
export CLAUDE_PLUGIN_DATA="$TEST_ROOT/repo-hygiene"
SESSION_ID="sess-live"
LIVE_MARKER=""
run_marker_path_to LIVE_MARKER "$CLAUDE_PLUGIN_DATA" "$SESSION_ID"
run_marker_write "$LIVE_MARKER"

payload() {
  jq -n --arg c "$1" --arg t "${2-Bash}" --arg s "${3-$SESSION_ID}" '{tool_name:$t, session_id:$s, tool_input:{command:$c}}'
}

guard_rc() {
  bash "${1:-$SCRIPT}" >/dev/null 2>&1
  echo $?
}

guard_exit() { payload "$@" | guard_rc; }

guard_decision() {
  local out rc
  out="$(payload "$@" | bash "$SCRIPT" 2>/dev/null)"
  rc=$?
  if ((rc == 2)); then
    echo deny
  elif ((rc != 0)); then
    echo "exit-$rc"
  elif [[ -z "$out" ]]; then
    echo allow
  else
    jq -r 'if .hookSpecificOutput.hookEventName == "PreToolUse" then .hookSpecificOutput.permissionDecision // "malformed" else "malformed" end' <<<"$out" 2>/dev/null || echo malformed
  fi
}

guard_exit_rawtool() {
  jq -n --argjson t "$1" --arg c "$2" --arg s "$SESSION_ID" '{tool_name:$t, session_id:$s, tool_input:{command:$c}}' | guard_rc
}

guard_exit_notool() {
  jq -n --arg c "$1" --arg s "$SESSION_ID" '{session_id:$s, tool_input:{command:$c}}' | guard_rc
}

guard_exit_session() { payload "$2" Bash "$1" | guard_rc; }

arm_nearly_idle() { printf '%s\n' "$nearly_idle" >"$LIVE_MARKER"; }

assert_marker_refreshed() {
  local refreshed
  read -r refreshed <"$LIVE_MARKER"
  if ((refreshed >= $(printf '%(%s)T' -1) - 5)); then pass "$1"; else fail "$1" "within 5s of now" "$refreshed"; fi
}

assert_marker_untouched() {
  local refreshed
  read -r refreshed <"$LIVE_MARKER"
  if [[ "$refreshed" == "$nearly_idle" ]]; then pass "$1"; else fail "$1" "$nearly_idle" "$refreshed"; fi
}

SKILL_MD="$(cd "$SCRIPT_DIR/.." && pwd)/SKILL.md"
MARKER_SCRIPT="$SCRIPT_DIR/clean-run-marker.sh"

help_out=$(bash "$SCRIPT" --help 2>&1)
assert_exit "--help exits 0" 0 $?
assert_not_contains "--help offers no ack prefix" "$help_out" "CLEAN_GUARD_ACK"

for cmd in 'for d in *(/); do git -C $d status; done' 'echo ${(f)"$(git branch)"}' 'x=a; ls ${=x}' \
  'echo "$(ls *(N))"' 'echo "a $(echo "$(ls *(N))") b"' \
  'zsh -c "ls *(N)"' 'ls *(N); zsh -c "ls *(N)"'; do
  assert_exit "allows a harmless zsh command: $cmd" 0 "$(guard_exit "$cmd")"
done
for cmd in \
  'for d in *(/); do rm -rf build; done' \
  'echo ${(f)"$(git stash drop)"}' \
  'ls *(N); git clean -fdx' \
  "ls *(e:'rm -rf build':)" \
  'cat =(rm -rf build)' \
  'echo "$(ls *(N); git clean -fdx)"' \
  'echo "$(echo "$(ls *(N); git clean -fdx)")"' \
  'bash -c "ls *(N)"' \
  'zsh -c "rm -rf *(N)"' \
  'ls *(N); zsh -c "rm -rf *(N)"' \
  'rm -rf *(N)' \
  'print "rm -rf build" | sh; ls *(N)'; do
  assert_exit "blocks a destructive or unread zsh command: $cmd" 2 "$(guard_exit "$cmd")"
done

for cmd in \
  "gh issue comment 7333 --body 'cleanup ran git branch -D feature/x'" \
  "gh issue create --title t --body \"run rm -rf build/ then git reset --hard\"" \
  "gh issue comment 1 --body 'git push origin --delete x and git stash drop'" \
  "gh pr comment 1 --body 'bash scripts/clean-caches.sh --apply'" \
  "echo 'git clean -fdx'" \
  "git commit -m 'drop git branch -D from the docs'" \
  "gh issue create --body-file - <<'EOF'
the body says git branch -D x and rm -rf build/
EOF"; do
  assert_exit "stays quiet on quoted text: $cmd" 0 "$(guard_exit "$cmd")"
done

for cmd in \
  "bash -c 'rm -rf build'" \
  "sh -c \"git clean -fdx\"" \
  "bash -c 'echo hi; git branch -D x'"; do
  assert_exit "blocks a shell -c operand: $cmd" 2 "$(guard_exit "$cmd")"
done
assert_exit "allows a shell -c operand that is benign" 0 "$(guard_exit "bash -c \"echo 'git branch -D'\"")"

assert_exit "still blocks a real branch delete after a quiet comment" 2 \
  "$(guard_exit "gh issue comment 1 --body 'x'; git branch -D feature/x")"

nested_cmds=(
  'x="$(git stash drop)"'
  '"$(rm -rf x)"'
  'echo "`git stash drop`"'
  'x="$(echo $(git stash drop))"'
  $'echo "$(echo \'$(x)\'; git stash drop)"'
  $'cat <<EOF\n$(git stash drop)\nEOF'
  $'cat <<EOF\ndon\'t `git reset --hard`\nEOF'
  $'gh pr create --body "$(cat <<EOF\nrun `git stash drop`\nEOF\n)"'
  "sudo bash -c 'git stash drop'"
  "timeout 5 bash -c 'git stash drop'"
  "env X=1 bash -c 'git stash drop'"
  "xargs bash -c 'git stash drop'"
  "eval 'git stash drop'"
  "eval \"git reset\" --hard"
  "eval eval eval 'git stash drop'"
  "ssh h \"git stash drop\""
  "ssh -p 22 -o BatchMode=yes h 'git reset --hard'"
  "bash <<< \"git stash drop\""
  "printf 'git stash drop\n' | bash"
  "echo 'rm -rf build' | sh -s"
  "printf 'git stash drop' | sudo bash"
  "echo 'git stash drop' | ssh h"
  $'bash <<\'EOF\'\ngit stash drop\nEOF'
  $'cat <<EOF | bash\ngit reset --hard\nEOF'
  $'cat <<EOF |\n$(date)\nrm -rf ~\nEOF\nbash'
  $'ssh h <<\'EOF\'\ngit reset --hard\nEOF'
  $'X=$(true <<A\nx\nA\n) bash <<A\ngit reset --hard\nA'
  $'cat <<E\n$(cat <<F\nf\nF\n)\nE\nbash <<G\ngit reset --hard\nG'
  $'<<A\nz\nA\nbash <<A\ngit reset --hard\nA\ncat <<A\nx\\\ny\nA'
  $'<<A\nz\nA\nbash <<A\ngit reset --hard\nA\necho @(cat <<B\nb\nB\n)'
  $'!(bash <<A\ngit reset --hard\nA\n)'
  "git --git-dir /r/.git reset --hard"
  "git --work-tree /r stash drop"
)
for cmd in "${nested_cmds[@]}"; do
  assert_exit "blocks a nested or wrapped command: $cmd" 2 "$(guard_exit "$cmd")"
done

literal_cmds=(
  "echo '\$(git stash drop)'"
  'echo "\$(git stash drop)"'
  'gh pr create --body "run \`git stash drop\` by hand"'
  $'cat <<\'EOF\'\n$(git stash drop) and `rm -rf x`\nEOF'
  $'cat <<EOF\ndon\'t run git branch -D x\nEOF'
  $'gh pr create --body "$(cat <<\'EOF\'\n1) don\'t run `git stash drop` (see "#1"\nEOF\n)"'
  "echo \$'\$(git stash drop)'"
  "eval 'echo hi'"
  "ssh h ls"
  "ssh -l h 'git stash drop'"
  "printf 'git status\n' | bash"
  $'bash <<\'EOF\'\necho hi\nEOF'
  $'cat <<A\ndocs\nA\nbash <<B\necho hi\nB'
  $'cat <<\'EOF\' > notes.md\ngit stash drop\nEOF'
  "echo 'rm -rf build' | tee bash"
  "bash scripts/x.sh <<< 'git stash drop'"
  "git --git-dir /r/.git status"
)
for cmd in "${literal_cmds[@]}"; do
  assert_exit "stays quiet on text bash does not run: $cmd" 0 "$(guard_exit "$cmd")"
done

assert_exit "PowerShell tool blocks a git global option with a separate value" 2 \
  "$(guard_exit "git --git-dir /r/.git reset --hard" PowerShell)"

parsed_words="$(
  # shellcheck source=hook-bash-parse.sh
  source "$SCRIPT_DIR/hook-bash-parse.sh"
  # shellcheck disable=SC2329 # false-positive: the parser calls it back by name
  report() { printf '%s|' "$#" "$5"; }
  hook::bash_parse_segments "gh issue comment --body 'git branch -D x'" report
)"
assert_contains "generated hook-bash-parse copy parses a quoted argument as one word" "$parsed_words" "5|git branch -D x|"

rm -f "$LIVE_MARKER"
assert_exit "no marker: git branch -D x is allowed" 0 "$(guard_exit "git branch -D x")"
assert_exit "no marker: rm -rf is allowed" 0 "$(guard_exit "rm -rf build/")"
assert_exit "no marker: PowerShell Remove-Item is allowed" 0 "$(guard_exit "Remove-Item -Recurse -Force obj" PowerShell)"

run_marker_write "$LIVE_MARKER"
assert_exit "live marker: git branch -D x is blocked" 2 "$(guard_exit "git branch -D x")"
assert_exit "live marker: another session is not gated" 0 "$(guard_exit_session "sess-other" "git branch -D x")"
assert_exit "live marker: unusable session id keeps the guard armed" 2 "$(guard_exit_session "../escape" "git branch -D x")"

printf '1\n' >"$LIVE_MARKER"
assert_exit "stale marker: git branch -D x is allowed" 0 "$(guard_exit "git branch -D x")"
if [[ -e "$LIVE_MARKER" ]]; then
  fail "stale marker is removed" "removed" "present"
else
  pass "stale marker is removed"
fi

nearly_idle=$(($(printf '%(%s)T' -1) - RUN_MARKER_IDLE_SECONDS + 60))
arm_nearly_idle
assert_exit "nearly idle marker: still blocks" 2 "$(guard_exit "git branch -D x")"
assert_marker_refreshed "a blocked destructive call refreshes the marker"

arm_nearly_idle
assert_exit "nearly idle marker: ordinary call is allowed" 0 "$(guard_exit "git status")"
assert_marker_untouched "an ordinary call does not refresh the marker"

arm_nearly_idle
assert_exit "nearly idle marker: skill-script dry-run is allowed" 0 \
  "$(guard_exit "bash /p/skills/clean/scripts/clean-caches.sh --dry-run --repo /r")"
assert_marker_refreshed "a skill-script dry-run refreshes the marker"

printf '1\n' >"$LIVE_MARKER"
assert_exit "stale marker: a skill-script call means the run is still going (an hour-long confirmation gate), so its apply stays blocked" 2 \
  "$(guard_exit "bash scripts/clean-caches.sh --apply --manifest /m")"
assert_file_exists "stale marker: a skill-script call keeps the marker" "$LIVE_MARKER"

mention_cmds=(
  "git add plugins/repo-hygiene/skills/clean/scripts/clean-batch.sh"
  "grep -n apply clean-batch.sh"
  "sudo bash scripts/clean-caches.sh --dry-run"
)
for cmd in "${mention_cmds[@]}"; do
  arm_nearly_idle
  guard_exit "$cmd" >/dev/null
  assert_marker_untouched "a script mention does not refresh the marker: $cmd"
done

arm_nearly_idle
guard_exit "bash -c 'bash scripts/clean-caches.sh --dry-run'" >/dev/null
assert_marker_refreshed "a skill-script dry-run inside bash -c refreshes the marker"

printf '1\n' >"$LIVE_MARKER"
assert_exit "stale marker: a comment naming a script is allowed" 0 \
  "$(guard_exit "gh issue comment 1 --body 'see clean-caches.sh'")"
assert_file_absent "stale marker: a comment naming a script removes it" "$LIVE_MARKER"

printf 'garbage\n' >"$LIVE_MARKER"
assert_exit "unreadable marker: still blocks" 2 "$(guard_exit "git branch -D x")"

data_dir_exit() { payload "git branch -D x" | CLAUDE_PLUGIN_DATA="$1" guard_rc; }
assert_exit "unset CLAUDE_PLUGIN_DATA keeps the guard armed" 2 "$(data_dir_exit "")"
assert_exit "another plugin's CLAUDE_PLUGIN_DATA keeps the guard armed" 2 "$(data_dir_exit "$TEST_ROOT/other-plugin")"
assert_exit "a CLAUDE_PLUGIN_DATA under a repo-hygiene-x dir keeps the guard armed" 2 \
  "$(data_dir_exit "$TEST_ROOT/repo-hygiene-x/other-plugin")"
assert_exit "repo-hygiene-<marketplace> data dir with no marker allows" 0 \
  "$(data_dir_exit "$TEST_ROOT/repo-hygiene-market")"
assert_exit "repo-hygiene-<marketplace> data dir with a trailing slash and no marker allows" 0 \
  "$(data_dir_exit "$TEST_ROOT/repo-hygiene-market/")"

NO_MODULES_DIR="$TEST_ROOT/no-hook-modules"
no_modules_exit() { payload "git stash drop" | guard_rc "$NO_MODULES_DIR/destructive-guard.sh"; }
mkdir -p "$NO_MODULES_DIR/lib"
cp "$SCRIPT" "$NO_MODULES_DIR/destructive-guard.sh"
cp "$SCRIPT_DIR/lib/run-marker.sh" "$NO_MODULES_DIR/lib/run-marker.sh"
assert_exit "missing hook-shell-words.sh exits 2" 2 "$(no_modules_exit)"

cp "$SCRIPT_DIR/hook-shell-words.sh" "$NO_MODULES_DIR/hook-shell-words.sh"
assert_exit "missing hook-bash-parse.sh exits 2" 2 "$(no_modules_exit)"

cp "$SCRIPT_DIR/hook-bash-parse.sh" "$NO_MODULES_DIR/hook-bash-parse.sh"
assert_exit "missing hook-git-parse.sh exits 2" 2 "$(no_modules_exit)"
assert_exit "missing session_id keeps the guard armed" 2 \
  "$(jq -n '{tool_name:"Bash", tool_input:{command:"git branch -D x"}}' | guard_rc)"
run_marker_write "$LIVE_MARKER"

for tier in scan scan-batch; do
  bash "$MARKER_SCRIPT" open --tier "$tier" --session "sess-$tier" --data-dir "$CLAUDE_PLUGIN_DATA" >/dev/null 2>&1
  assert_exit "open --tier $tier exits 0" 0 $?
  if [[ -e "$CLAUDE_PLUGIN_DATA/clean-run/sess-$tier.open" ]]; then
    fail "open --tier $tier writes no marker" "absent" "present"
  else
    pass "open --tier $tier writes no marker"
  fi
done
for tier in caches build git stash tree all caches-batch tree-batch; do
  bash "$MARKER_SCRIPT" open --tier "$tier" --session "sess-$tier" --data-dir "$CLAUDE_PLUGIN_DATA" >/dev/null 2>&1
  assert_exit "open --tier $tier exits 0" 0 $?
  if [[ -e "$CLAUDE_PLUGIN_DATA/clean-run/sess-$tier.open" ]]; then
    pass "open --tier $tier writes the marker"
  else
    fail "open --tier $tier writes the marker" "present" "absent"
  fi
done
assert_exit "marker armed by the script gates the guard" 2 "$(guard_exit_session "sess-caches" "git branch -D x")"
bash "$MARKER_SCRIPT" close --session "sess-caches" --data-dir "$CLAUDE_PLUGIN_DATA" >/dev/null 2>&1
assert_exit "close exits 0" 0 $?
assert_exit "closed run: the guard lets git branch -D x through" 0 "$(guard_exit_session "sess-caches" "git branch -D x")"
bash "$MARKER_SCRIPT" close --session "sess-caches" --data-dir "$CLAUDE_PLUGIN_DATA" >/dev/null 2>&1
assert_exit "close is idempotent" 0 $?
bash "$MARKER_SCRIPT" open --tier caches --session "sess-x" --data-dir '${CLAUDE_PLUGIN_DATA}' >/dev/null 2>&1
assert_exit "open refuses an unsubstituted data dir" 2 $?
bash "$MARKER_SCRIPT" open --tier caches --session "../x" --data-dir "$CLAUDE_PLUGIN_DATA" >/dev/null 2>&1
assert_exit "open refuses an unusable session id" 2 $?
bash "$MARKER_SCRIPT" open --session "sess-x" --data-dir "$CLAUDE_PLUGIN_DATA" >/dev/null 2>&1
assert_exit "open without --tier is a usage error" 2 $?

for cmd in \
  "rm -rf build/" \
  "rm -Rf build/" \
  "rm -r -f build/" \
  "rm -f -r build/" \
  "rm --recursive --force build/" \
  "git clean -fdx" \
  "git clean --force -d" \
  "git -C /tmp/x clean -fdx" \
  "git --git-dir=/tmp/x/.git clean -f" \
  "git -c gc.auto=0 clean -f" \
  "git -C /tmp/x reset --hard origin/main" \
  "git reset --hard origin/main" \
  "git checkout -- ." \
  "git -C /tmp/x checkout -- ." \
  "git stash drop" \
  "git stash drop stash@{0}" \
  "git stash clear" \
  "git -C /tmp/x stash drop" \
  "Remove-Item -Recurse -Force obj"; do
  assert_exit "blocks: $cmd" 2 "$(guard_exit "$cmd")"
done

registered_matcher="$(awk '
  /^---[[:space:]]*$/ { fm++; next }
  fm == 1 && /^[[:space:]]*-[[:space:]]*matcher:/ { m = $0 }
  fm == 1 && /destructive-guard\.sh/ && m != "" { print m; exit }
' "$SKILL_MD")"
assert_contains "hook registration reaches the Bash tool" "$registered_matcher" "Bash"
assert_contains "hook registration reaches the PowerShell tool" "$registered_matcher" "PowerShell"

for cmd in \
  "Remove-Item -Recurse -Force obj" \
  "Remove-Item -Force -Recurse bin" \
  "Remove-Item -Path build -Recurse -Force"; do
  assert_exit "blocks via PowerShell tool: $cmd" 2 "$(guard_exit "$cmd" PowerShell)"
done

assert_exit "allows benign PowerShell tool call" 0 "$(guard_exit "Get-ChildItem -Recurse" PowerShell)"

ps_ack='$env:CLEAN_GUARD_ACK=1;'
for cmd in \
  "$ps_ack Remove-Item -Recurse -Force obj" \
  "$ps_ack git stash drop 'stash@{0}'" \
  "$ps_ack git reset --hard origin/main" \
  "\$env:CLEAN_GUARD_ACK=\"1\"; Remove-Item -Recurse -Force obj" \
  "\$env:CLEAN_GUARD_ACK = '1' ; Remove-Item -Recurse -Force obj"; do
  assert_exit "a former PowerShell ack spelling still denies: $cmd" deny "$(guard_decision "$cmd" PowerShell)"
done

if command -v pwsh >/dev/null 2>&1; then
  PS_FIX="$(mktemp -d)" || exit 2
  ps_git=(git -C "$PS_FIX" -c user.email=t@example.invalid -c user.name=t)
  if git init -q "$PS_FIX" 2>/dev/null &&
    "${ps_git[@]}" commit -q --allow-empty -m base 2>/dev/null; then
    stash_count() { git -C "$PS_FIX" stash list | wc -l | tr -d '[:space:]'; }
    make_stash() {
      printf '%s\n' "$1" >"$PS_FIX/f.txt"
      "${ps_git[@]}" add f.txt
      "${ps_git[@]}" stash push -q -m "$1"
    }
    make_stash one
    make_stash two
    before="$(stash_count)"

    PS_FIX_NATIVE="$(cygpath -m "$PS_FIX" 2>/dev/null || printf '%s' "$PS_FIX")"

    pwsh -NoProfile -NonInteractive -Command \
      "git -C '$PS_FIX_NATIVE' stash drop stash@{0}" >/dev/null 2>&1
    unquoted_rc=$?
    assert_exit "pwsh: unquoted stash selector fails" nonzero \
      "$([[ $unquoted_rc -ne 0 ]] && echo nonzero || echo "zero")"
    assert_exit "pwsh: unquoted stash selector drops nothing" "$before" "$(stash_count)"

    pwsh -NoProfile -NonInteractive -Command \
      "git -C '$PS_FIX_NATIVE' stash drop 'stash@{0}'" >/dev/null 2>&1
    assert_exit "pwsh: quoted stash selector succeeds" 0 $?
    assert_exit "pwsh: quoted stash selector drops one stash" "$((before - 1))" "$(stash_count)"
  else
    skip_case "pwsh stash-selector cases: git fixture could not be created"
  fi
  rm -rf "$PS_FIX"
else
  skip_case "pwsh not on PATH: live PowerShell stash-selector quoting not verified"
fi

for cmd in \
  "Remove-Item -Recurse -Force obj # $ps_ack" \
  "# $ps_ack Remove-Item -Recurse -Force obj" \
  "Write-Host \"$ps_ack\"; Remove-Item -Recurse -Force obj" \
  "'$ps_ack'; Remove-Item -Recurse -Force obj" \
  "Remove-Item -Recurse -Force obj; \$env:CLEAN_GUARD_ACK=1" \
  "Get-ChildItem | ForEach-Object { \$env:CLEAN_GUARD_ACK=1 }; Remove-Item -Recurse -Force obj" \
  "Get-Location; $ps_ack Remove-Item -Recurse -Force obj" \
  "\$env:CLEAN_GUARD_ACK=0; Remove-Item -Recurse -Force obj" \
  "\$env:CLEAN_GUARD_ACK=''; Remove-Item -Recurse -Force obj" \
  "\$env:CLEAN_GUARD_ACK=\$null; Remove-Item -Recurse -Force obj" \
  "\$env:CLEAN_GUARD_ACK=10; Remove-Item -Recurse -Force obj" \
  "\$env:CLEAN_GUARD_ACK=1 Remove-Item -Recurse -Force obj" \
  "\$env:CLEAN_GUARD_ACK=1 | Remove-Item -Recurse -Force obj" \
  "\$env:CLEAN_GUARD_ACKX=1; Remove-Item -Recurse -Force obj" \
  "\$env:CLEAN_GUARD_ACK=\"1; Remove-Item -Recurse -Force obj\"" \
  "CLEAN_GUARD_ACK=1 Remove-Item -Recurse -Force obj"; do
  assert_exit "a former PowerShell ack spelling does not bypass: $cmd" 2 "$(guard_exit "$cmd" PowerShell)"
done

assert_exit "PowerShell ack spelling is not an ack on the Bash tool" 2 "$(guard_exit "$ps_ack git stash drop" Bash)"
assert_exit "Bash ack is not accepted inside a comment" 2 "$(guard_exit "git stash drop # CLEAN_GUARD_ACK=1" Bash)"
assert_exit "Bash ack is not accepted after the command" 2 "$(guard_exit "git stash drop stash@{0}; CLEAN_GUARD_ACK=1" Bash)"

ps_reason=$(jq -n '{tool_name:"PowerShell",tool_input:{command:"Remove-Item -Recurse -Force obj"}}' | bash "$SCRIPT" 2>&1 >/dev/null)
assert_contains "PowerShell block reason hands the command over to run in PowerShell" "$ps_reason" \
  $'run it themselves in PowerShell:\nRemove-Item -Recurse -Force obj'
assert_not_contains "PowerShell block reason offers no ack spelling" "$ps_reason" "CLEAN_GUARD_ACK"

ungated_tools=(Foo powershell Powershell "PowerShell " " Bash" "bash" "Bash2" "123" "null" "")
for tool in "${ungated_tools[@]}"; do
  label="tool_name '${tool}'"
  [[ -n "$tool" ]] || label="tool_name empty string"
  assert_exit "$label: bare destructive still blocked" 2 "$(guard_exit "git stash drop" "$tool")"
  assert_exit "$label: Bash ack prefix grants nothing" 2 "$(guard_exit "CLEAN_GUARD_ACK=1 git clean -fdx" "$tool")"
  assert_exit "$label: PowerShell ack spelling grants nothing" 2 \
    "$(guard_exit "$ps_ack Remove-Item -Recurse -Force obj" "$tool")"
  assert_exit "$label: benign command still allowed" 0 "$(guard_exit "git status" "$tool")"
done

assert_exit "tool_name null: bare destructive still blocked" 2 "$(guard_exit_rawtool null "git stash drop")"
assert_exit "tool_name null: Bash ack prefix grants nothing" 2 "$(guard_exit_rawtool null "CLEAN_GUARD_ACK=1 git clean -fdx")"
assert_exit "tool_name 123: bare destructive still blocked" 2 "$(guard_exit_rawtool 123 "git stash drop")"
assert_exit "tool_name 123: Bash ack prefix grants nothing" 2 "$(guard_exit_rawtool 123 "CLEAN_GUARD_ACK=1 git clean -fdx")"
assert_exit "tool_name absent: bare destructive still blocked" 2 "$(guard_exit_notool "git stash drop")"
assert_exit "tool_name absent: Bash ack prefix grants nothing" 2 "$(guard_exit_notool "CLEAN_GUARD_ACK=1 git clean -fdx")"
assert_exit "tool_name absent: PowerShell ack spelling grants nothing" 2 \
  "$(guard_exit_notool "$ps_ack Remove-Item -Recurse -Force obj")"
assert_exit "tool_name absent: benign command still allowed" 0 "$(guard_exit_notool "git status")"

ungated_reason=$(jq -n '{tool_name:"Foo",tool_input:{command:"git clean -fdx"}}' | bash "$SCRIPT" 2>&1 >/dev/null)
assert_contains "ungated tool block reason names the guard" "$ungated_reason" "destructive guard"
assert_contains "ungated tool block reason hands the step to the user" "$ungated_reason" "run themselves with the ! prefix"
assert_not_contains "ungated tool block reason offers no ack spelling" "$ungated_reason" "CLEAN_GUARD_ACK"

for cmd in \
  "bash /d/plugins/clean-batch.sh --tier all --apply --batch-plan /tmp/p" \
  "bash scripts/remove-path.sh --apply /d/repos/foo" \
  "bash \"scripts/remove-path.sh\" --apply /d/repos/foo" \
  "bash scripts/remove-path.sh '--apply' /d/repos/foo" \
  "bash scripts/clean-caches.sh --apply; echo done" \
  "bash scripts/clean-caches.sh --apply;true" \
  "bash scripts/git-prune.sh --apply&&echo done" \
  "(bash scripts/remove-path.sh --apply /d/repos/foo)" \
  "bash scripts/clean-build.sh --apply&" \
  "git worktree remove --force;true" \
  "bash scripts/git-tree-reset.sh --apply" \
  "bash scripts/git-tree-reset-batch.sh --apply" \
  "bash scripts/git-branch-delete.sh --capture /tmp/c.tsv --apply feature/x" \
  "bash scripts/clean-caches.sh --apply --manifest /tmp/m" \
  "bash scripts/clean-build.sh --apply --include-caches --manifest /tmp/m" \
  "bash scripts/git-prune.sh --apply" \
  "git worktree remove --force /d/worktrees/x" \
  "git worktree remove -f /d/worktrees/x" \
  "git -C /d/repo worktree remove --force /d/worktrees/x" \
  "git branch -D feature/x" \
  "git branch -d feature/x" \
  "git branch --delete --force x" \
  "git branch -df x" \
  "git branch -fd x" \
  "git branch -vD x" \
  "git -C /d/repo branch -D x" \
  "git --no-pager branch -D x" \
  "git -p branch -D x" \
  "git --no-pager clean -fd" \
  "git branch \"-d\" x" \
  "git branch a b -D" \
  "git branch --merged | xargs git branch -d" \
  "git push origin --delete feature/x" \
  "git push origin --delete refs/heads/feature/x" \
  "git push --delete origin x" \
  "git push -d origin x" \
  "git push origin :feature/x" \
  "git push origin :refs/heads/x" \
  "git push origin ':feature/x'" \
  "git -C /d/repo push origin --delete x" \
  "git --no-optional-locks push origin --delete x" \
  "git push origin +:refs/heads/x" \
  "git push origin +:feature/x" \
  "git push origin \"+:refs/heads/x\"" \
  "git push origin '+:refs/heads/x'" \
  "git push origin \"--delete\" x" \
  "git push origin '--delete' x" \
  "git push origin --delete -oconfirmed x" \
  "git push --dry-run origin main; git push origin --delete x" \
  "git push -d origin x; ls -n"; do
  assert_exit "blocks: $cmd" 2 "$(guard_exit "$cmd")"
done

assert_exit "blocks a quoted backslash script path" 2 \
  "$(guard_exit "bash 'scripts\\clean-caches.sh' --apply")"

for cmd in \
  "bash scripts/clean-batch.sh --tier caches --dry-run --repo /d/repos/foo" \
  "bash scripts/remove-path.sh --dry-run /d/repos/foo" \
  "bash scripts/git-tree-reset.sh --dry-run" \
  "bash scripts/git-branch-delete.sh --capture /tmp/c.tsv --dry-run feature/x" \
  "git worktree remove /d/worktrees/x" \
  "git branch" \
  "git branch -a" \
  "git branch -r" \
  "git branch -vv" \
  "git branch --list" \
  "git branch --list 'feature/*'" \
  "git branch --show-current" \
  "git branch --merged main" \
  "git branch --sort=-committerdate" \
  "git branch -m old new" \
  "git branch -c old new" \
  "git branch -u origin/main" \
  "git branch feature-d" \
  "git branch -a; ls -d /tmp" \
  "git branch --merged | xargs -d x echo" \
  "git -C /d/repo branch -a" \
  "git --no-pager branch -a" \
  "git push" \
  "git push -oconfirmed origin main" \
  "git push origin main" \
  "git push origin HEAD:refs/heads/x" \
  "git push -u origin feature-d" \
  "git push --force-with-lease origin x" \
  "git push --delete --dry-run origin x" \
  "git push -d -n origin x" \
  "git push -dn origin x" \
  "git push origin :"; do
  assert_exit "allows (not matched by is_destructive): $cmd" 0 "$(guard_exit "$cmd")"
done

assert_exit "a former ack prefix still denies clean-batch --apply" deny \
  "$(guard_decision "CLEAN_GUARD_ACK=1 bash scripts/clean-batch.sh --tier all --apply --batch-plan /tmp/p")"
assert_exit "a former PowerShell ack still denies remove-path --apply" deny \
  "$(guard_decision "$ps_ack bash scripts/remove-path.sh --apply /d/repos/foo" PowerShell)"
assert_exit "a former ack prefix still denies git branch -D" deny "$(guard_decision "CLEAN_GUARD_ACK=1 git branch -D x")"
assert_exit "a former ack prefix still denies git push --delete" deny "$(guard_decision "CLEAN_GUARD_ACK=1 git push origin --delete x")"
assert_exit "a former PowerShell ack still denies git branch -D" deny "$(guard_decision "$ps_ack git branch -D x" PowerShell)"
assert_exit "PowerShell tool blocks git branch -D without the ack" 2 "$(guard_exit "git branch -D x" PowerShell)"
assert_exit "Bash ack prefix grants nothing to git branch -D on an ungated tool" 2 "$(guard_exit "CLEAN_GUARD_ACK=1 git branch -D x" Foo)"

reason=$(jq -n '{tool_name:"Bash",tool_input:{command:"git clean -fdx"}}' | bash "$SCRIPT" 2>&1 >/dev/null)
assert_contains "block reason names the guard" "$reason" "destructive guard"
assert_contains "block reason ends with the command to run with the ! prefix" "$reason" \
  $'run it themselves with the ! prefix:\n! git clean -fdx'
assert_not_contains "block reason offers no ack spelling" "$reason" "CLEAN_GUARD_ACK"
for unsafe in $'git clean -fdx main\xe2\x80\xae' $'git clean -fdx\e[2K' $'git clean -fdx ma\xe2\x80\x8bin' $'git clean -fdx \xef\xbb\xbfmain'; do
  label=$(printf '%q' "$unsafe")
  reason=$(jq -n --arg c "$unsafe" '{tool_name:"Bash",tool_input:{command:$c}}' | bash "$SCRIPT" 2>&1 >/dev/null)
  assert_exit "$label is denied" 2 "$(guard_exit "$unsafe")"
  assert_contains "$label drops the owner tail" "$reason" "holds characters that cannot be shown safely"
  assert_not_contains "$label is not repeated" "$reason" "! prefix"
  assert_not_contains "$label: the raw command is not in the reason" "$reason" "$unsafe"
done

assert_exit "a former ack prefix still denies git clean" deny "$(guard_decision "CLEAN_GUARD_ACK=1 git clean -fdx -e node_modules/")"
assert_exit "a former ack prefix still denies reset --hard" deny "$(guard_decision "CLEAN_GUARD_ACK=1 git reset --hard origin/main")"
assert_exit "a former ack prefix still denies stash drop" deny "$(guard_decision "CLEAN_GUARD_ACK=1 git stash drop stash@{1}")"
assert_exit "unacknowledged destructive command is denied" deny "$(guard_decision "git stash drop stash@{1}")"
assert_exit "a safe command behind a former ack prefix is allowed without a prompt" allow "$(guard_decision "CLEAN_GUARD_ACK=1 git status")"
assert_exit "a PowerShell safe command behind a former ack spelling is allowed without a prompt" allow \
  "$(guard_decision "$ps_ack Get-ChildItem" PowerShell)"
assert_exit "safe command is allowed without a prompt" allow "$(guard_decision "git status")"

deny_out="$(jq -n --arg s "$SESSION_ID" '{tool_name:"Bash",session_id:$s,tool_input:{command:"git reset --hard origin/main"}}' |
  bash "$SCRIPT" 2>&1)"
assert_contains "deny reason names the guard" "$deny_out" "destructive guard"
assert_contains "deny reason quotes the exact command after the ! prefix" "$deny_out" "! git reset --hard origin/main"
assert_not_contains "the guard never prints an ask decision" "$deny_out" '"ask"'

for cmd in "git status" "rm file.txt" "git clean -n" "git clean -nx" "git clean -x" "ls -rf" "dotnet build" "git stash list" "git stash show stash@{0}"; do
  assert_exit "allows: $cmd" 0 "$(guard_exit "$cmd")"
done

killed=$(
  jq -n '{tool_input:{command:"git clean -fdx"}}' | CLAUDE_PLUGIN_OPTION_CLEAN_DESTRUCTIVE_GUARD_ENABLED=false bash "$SCRIPT" >/dev/null 2>&1
  echo $?
)
assert_exit "kill switch allows everything" 0 "$killed"
assert_exit "split variable on heredoc stage piped to bash still blocks" 2 \
  "$(guard_exit $'o=\'-a log\'; tee $o <<\'E\' | bash\ngit stash drop\nE')"
assert_exit "nested zsh -c here-doc after glob qualifier blocks git stash drop" 2 \
  "$(guard_exit $'zsh -c \'ls *(N)\nsh <<E\ngit stash drop\nE\'')"
assert_exit "outer zsh here-doc after glob qualifier blocks git stash drop" 2 \
  "$(SHELL=/bin/zsh guard_exit $'ls *(N)\nsh <<E\ngit stash drop\nE')"
assert_exit "multi-value loop piped to sh blocks even when harmless value sorts last" 2 \
  "$(guard_exit "for x in 'rm -rf build' 'seq 3'; do printf '%s ' \$x | sh; done")"
assert_exit "multi-value loop piped to sh blocks even when comment prefix sorts last" 2 \
  "$(guard_exit "for x in '' '#'; do printf '%s\n' \"\$x rm -rf build\" | sh; done")"

empty=$(
  printf '{}' | bash "$SCRIPT" >/dev/null 2>&1
  echo $?
)
assert_exit "empty tool_input exits 0" 0 "$empty"

NOJQ_DIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_ROOT" "$NOJQ_DIR"' EXIT
for bin in bash cat grep sed; do
  ln -s "$(command -v "$bin")" "$NOJQ_DIR/$bin" 2>/dev/null || true
done

nojq_exit() {
  printf '{"tool_input":{"command":"%s"}}' "$1" | PATH="$NOJQ_DIR" "$NOJQ_DIR/bash" "$SCRIPT" >/dev/null 2>&1
  echo $?
}

if [[ "$(PATH="$NOJQ_DIR" "$NOJQ_DIR/bash" -c 'command -v jq >/dev/null 2>&1 && echo have-jq; echo ok' 2>/dev/null)" == "ok" ]]; then
  assert_exit "no jq: blocks raw destructive payload" 2 "$(nojq_exit "git clean -fdx")"
  assert_exit "no jq: blocks rm -rf payload" 2 "$(nojq_exit "rm -rf build/")"
  assert_exit "no jq: blocks git branch -D payload" 2 "$(nojq_exit "git branch -D x")"
  assert_exit "no jq: blocks git push --delete payload" 2 "$(nojq_exit "git push origin --delete x")"
  assert_exit "no jq: benign push payload passes" 0 "$(nojq_exit "git push origin main")"
  assert_exit "no jq: benign payload passes" 0 "$(nojq_exit "git status")"
  assert_exit "no jq: ack prefix does NOT bypass (unverifiable)" 2 "$(nojq_exit "CLEAN_GUARD_ACK=1 git clean -fdx")"
  assert_exit "no jq: PowerShell ack does NOT bypass (unverifiable)" 2 "$(nojq_exit "$ps_ack Remove-Item -Recurse -Force obj")"
  reason=$(printf '{"tool_input":{"command":"git clean -fdx"}}' | PATH="$NOJQ_DIR" "$NOJQ_DIR/bash" "$SCRIPT" 2>&1 >/dev/null)
  assert_contains "no jq: block reason names degraded mode" "$reason" "degraded mode: jq not found"
else
  skip_case "degraded-mode cases: PATH sandbox not functional on this platform"
fi

if [[ "$FAILED" -eq 0 ]]; then
  printf '\nAll %d checks passed.\n' "$CASE_NUM"
  exit 0
fi
printf '\n%d/%d checks failed.\n' "$FAILED" "$CASE_NUM" >&2
exit 1
