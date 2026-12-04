#!/usr/bin/env bash
# test-scope: plugins/powershell-format/hooks/hooks.json plugins/powershell-format/git-hooks/lint.sh plugins/powershell-format/.claude-plugin/plugin.json plugins/powershell-format/hooks/exec-bash.mjs plugins/powershell-format/hooks/end-of-turn-seen.sh
# shellcheck disable=SC2016  # literal PowerShell variable syntax: single quotes are intentional
set -uo pipefail
unset CLAUDECODE AI_AGENT GIT_DIR GIT_WORK_TREE GIT_CONFIG GIT_INDEX_FILE CLAUDE_PLUGIN_OPTION_POWERSHELL_FORMAT_END_OF_TURN CLAUDE_PLUGIN_OPTION_POWERSHELL_FORMAT_ENABLED

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HOOK_DIR/.." && pwd)"
REPO_ROOT="$(cd "$PLUGIN/../.." && pwd)"
for tool in node jq pwsh git; do
  command -v "$tool" >/dev/null 2>&1 || {
    echo "SKIP: $tool not on PATH -- end-of-turn tests skipped"
    exit 0
  }
done

if ! pwsh -NoProfile -NonInteractive -Command 'if (Get-Module -ListAvailable -Name PSScriptAnalyzer) { exit 0 } else { exit 1 }' >/dev/null 2>&1; then
  echo "SKIP: PSScriptAnalyzer module not installed -- end-of-turn tests skipped"
  exit 0
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
export GIT_CONFIG_GLOBAL="$WORK/no-global" GIT_CONFIG_NOSYSTEM=1

PASS=0
FAIL=0
expect() {
  if [[ "$2" == "$3" ]]; then
    echo "ok: $1"
    PASS=$((PASS + 1))
  else
    echo "FAIL: $1: want [$2] got [$3]" >&2
    FAIL=$((FAIL + 1))
  fi
}

mapfile -t ARGS < <(jq -r '.hooks.Stop[0].hooks[0].args[]' "$PLUGIN/hooks/hooks.json" | sed "s#\${CLAUDE_PLUGIN_ROOT}#$PLUGIN#g")
expect "the Stop row launches node with the end-of-turn gate, in the background (async) with rewake" \
  "node --run-if-unset-or-true POWERSHELL_FORMAT_ENABLED --require-true POWERSHELL_FORMAT_END_OF_TURN --end-of-turn async=true asyncRewake=true" \
  "$(jq -r '.hooks.Stop[0].hooks[0].command' "$PLUGIN/hooks/hooks.json") ${ARGS[1]} ${ARGS[2]} ${ARGS[3]} ${ARGS[4]} ${ARGS[6]} $(jq -r '.hooks.Stop[0].hooks[0] | "async=\(.async) asyncRewake=\(.asyncRewake)"' "$PLUGIN/hooks/hooks.json")"

R="$WORK/repo"
git init -q -b main "$R"
git -C "$R" config user.name t
git -C "$R" config user.email t@example.invalid
printf "@{ IncludeRules = @('PSAvoidGlobalVars') }\n" >"$R/PSScriptAnalyzerSettings.psd1"
printf 'Get-Date\n' >"$R/a.ps1"
git -C "$R" add -A
git -C "$R" commit -q -m seed

export CLAUDE_PLUGIN_DATA="$WORK/data"
stop() {
  local active="$1" err rc sid="${SID:-s$BASHPID-$RANDOM}"
  shift
  err="$(cd "$R" && printf '{"session_id":"%s","hook_event_name":"Stop","stop_hook_active":%s,"cwd":"%s"}' "$sid" "$active" "$R" |
    env "$@" node "${ARGS[@]}" 2>&1 >/dev/null)"
  rc=$?
  printf '%s|%s' "$rc" "$err"
}

findings() { printf '%s' "${1%$'\n'*}"; }
FINDING="a.ps1:2: [Warning] PSAvoidGlobalVars: Found global variable 'global:foo'."
printf 'Get-Date\n$global:foo = 1\n' >"$R/a.ps1"
expect "off by default: an uncommitted finding does not block" "0|" "$(stop false)"
expect "on: an uncommitted finding on a changed line exits 2 with the finding" "2|$FINDING" \
  "$(findings "$(stop false CLAUDE_PLUGIN_OPTION_POWERSHELL_FORMAT_END_OF_TURN=true)")"
expect "on: nothing is rewritten" "$(printf 'Get-Date\n$global:foo = 1')" "$(cat "$R/a.ps1")"
ON=CLAUDE_PLUGIN_OPTION_POWERSHELL_FORMAT_END_OF_TURN=true
expect "rewake guard: a session's first report of a finding exits 2" "2|$FINDING" "$(findings "$(SID=loop stop false "$ON")")"
expect "rewake guard: the same finding again in that session exits 0 silently" "0|" "$(SID=loop stop false "$ON")"
expect "rewake guard: another session gets the finding" "2|$FINDING" "$(findings "$(SID=other stop false "$ON")")"
printf 'Get-Date\n\n$global:foo = 1\n' >"$R/a.ps1"
out="$(SID=loop stop false "$ON")"
expect "rewake guard: a changed finding in the first session exits 2 again" "2|yes" \
  "${out%%|*}|$([[ "$out" == *"a.ps1:3:"* ]] && echo yes)"
printf 'Get-Date\n$global:foo = 1\n' >"$R/a.ps1"
SID=back stop false "$ON" >/dev/null
git -C "$R" checkout -q a.ps1
expect "rewake guard: a clean check in that session exits 0" "0|" "$(SID=back stop false "$ON")"
printf 'Get-Date\n$global:foo = 1\n' >"$R/a.ps1"
expect "rewake guard: a finding that comes back after a clean check exits 2 again" "2|$FINDING" \
  "$(findings "$(SID=back stop false "$ON")")"
expect "on: stop_hook_active means it already blocked this turn" "0|" \
  "$(stop true CLAUDE_PLUGIN_OPTION_POWERSHELL_FORMAT_END_OF_TURN=true)"
expect "on: the plugin kill switch wins" "0|" \
  "$(stop false CLAUDE_PLUGIN_OPTION_POWERSHELL_FORMAT_END_OF_TURN=true CLAUDE_PLUGIN_OPTION_POWERSHELL_FORMAT_ENABLED=false)"
NOTOOL="$WORK/no-pwsh"
mkdir -p "$NOTOOL"
for t in node git bash sh sed awk cat mktemp rm dirname grep tr jq; do
  ln -s "$(command -v "$t")" "$NOTOOL/$t"
done
expect "on: a missing pwsh passes silently" "0|" \
  "$(stop false CLAUDE_PLUGIN_OPTION_POWERSHELL_FORMAT_END_OF_TURN=true PATH="$NOTOOL")"
SID=back stop false "$ON" PATH="$NOTOOL" >/dev/null
expect "rewake guard: a run with pwsh missing keeps the record, so the same finding stays quiet" "0|" \
  "$(SID=back stop false "$ON")"
NOMOD="$WORK/no-module"
mkdir -p "$NOMOD"
printf '#!/usr/bin/env bash\nexit 3\n' >"$NOMOD/pwsh"
chmod +x "$NOMOD/pwsh"
expect "on: a missing PSScriptAnalyzer passes silently" "0|" \
  "$(stop false CLAUDE_PLUGIN_OPTION_POWERSHELL_FORMAT_END_OF_TURN=true PATH="$NOMOD:$NOTOOL")"
git -C "$R" checkout -q a.ps1
expect "on: a clean work tree passes" "0|" "$(stop false CLAUDE_PLUGIN_OPTION_POWERSHELL_FORMAT_END_OF_TURN=true)"

CENSUS="$REPO_ROOT/scripts/hook-census.sh"
if [[ -f "$CENSUS" ]] && command -v strace >/dev/null 2>&1 && strace -qq -o /dev/null -e trace=execve true 2>/dev/null; then
  out="$(bash "$CENSUS" powershell-format Stop powershell-format.sh \
    '{"session_id":"census","hook_event_name":"Stop","stop_hook_active":false,"cwd":"@DIR@"}' --check 'test ! -s "$HOOK_STDOUT"')"
  expect "spawn budget: with the option off a Stop costs only the node launcher" "spawns=1" "${out%% *}"
else
  echo "NOTE: a working strace or scripts/hook-census.sh is absent; the spawn budget case did not run."
fi

echo "powershell-format end-of-turn: $PASS passed, $FAIL failed"
((FAIL == 0))
