#!/usr/bin/env bash
# test-scope: plugins/powershell-format/.claude-plugin/plugin.json plugins/powershell-format/git-hooks/lint.sh
# test-scope: plugins/powershell-format/git-hooks/entries.json plugins/powershell-format/git-hooks/psscriptanalyzer.ps1 plugins/powershell-format/git-hooks/adapters.sh
# test-scope: plugins/powershell-format/lib/git-hooks/check-lib.sh plugins/powershell-format/lib/git-hooks/install.mjs plugins/powershell-format/lib/git-hooks/resolve-tool.sh
# shellcheck disable=SC2016  # literal PowerShell variable syntax: single quotes are intentional
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG GIT_INDEX_FILE CLAUDECODE AI_AGENT CLAUDE_PLUGIN_DATA

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHECK="$HERE/format.sh"
PLUGIN="$(cd "$HERE/.." && pwd)"
# shellcheck source=../lib/real-tool.sh
source "$PLUGIN/lib/real-tool.sh"
if ! command -v pwsh >/dev/null 2>&1 || ! pwsh -NoProfile -NonInteractive -Command 'if (Get-Module -ListAvailable -Name PSScriptAnalyzer) { exit 0 } else { exit 1 }' >/dev/null 2>&1; then
  echo "SKIP: pwsh with PSScriptAnalyzer not available -- format entry tests skipped"
  exit 0
fi

WORK="$(mktemp -d)" || exit 2
trap 'rm -rf "$WORK"' EXIT
export GIT_CONFIG_GLOBAL="$WORK/no-global" GIT_CONFIG_NOSYSTEM=1

# shellcheck source=powershell-format-test-helpers.sh
source "$HERE/powershell-format-test-helpers.sh"

SETTINGS_BODY="@{
    IncludeRules = @('PSUseCorrectCasing', 'PSAvoidGlobalVars')
    Rules = @{ PSUseCorrectCasing = @{ Enable = \$true } }
}"

new_repo
printf 'get-childitem .\n' >"$REPO/a.ps1"
git -C "$REPO" add a.ps1
expect "a staged miscased file is rewritten, listed on stdout, and exits 0" "0|a.ps1|" "$(check "$REPO")"
expect "the rewrite is in the work tree" "Get-ChildItem ." "$(cat "$REPO/a.ps1")"
expect "the rewrite is re-staged: the index holds the formatted bytes" "Get-ChildItem ." "$(git -C "$REPO" show :a.ps1)"
expect "re-staged: no unstaged change remains" "" "$(git -C "$REPO" diff --name-only)"

new_repo
printf 'get-childitem .\n' >"$REPO/a.ps1"
git -C "$REPO" add a.ps1
git -C "$REPO" commit -q -m unformatted --no-verify
printf 'get-childitem .\nget-date\n' >"$REPO/a.ps1"
git -C "$REPO" add a.ps1
expect "only the line the commit adds is formatted" "0|a.ps1|" "$(check "$REPO")"
expect "the untouched miscased line keeps its bytes in the index" "$(printf 'get-childitem .\nGet-Date')" "$(git -C "$REPO" show :a.ps1)"

new_repo
printf 'get-childitem .\nget-date' >"$REPO/a.ps1"
git -C "$REPO" add a.ps1
git -C "$REPO" commit -q -m no-final-newline --no-verify
printf 'get-item .\nget-childitem .\nget-date' >"$REPO/a.ps1"
git -C "$REPO" add a.ps1
check "$REPO" >/dev/null
expect "an untouched last line with no final newline keeps its bytes" "$(printf 'Get-Item .\nget-childitem .\nget-datex')" "$(
  git -C "$REPO" show :a.ps1
  printf x
)"
printf 'get-item .\nget-childitem .\nget-date\nget-host' >"$REPO/a.ps1"
git -C "$REPO" add a.ps1
check "$REPO" >/dev/null
expect "an added last line gets a final newline, and the line it follows counts as changed" "$(printf 'Get-Item .\nget-childitem .\nGet-Date\nGet-Host\nx')" "$(
  git -C "$REPO" show :a.ps1
  printf x
)"

new_repo
printf 'function A {\n    get-childitem .\n}\n\nfunction B {\n    get-childitem .\n    get-date\n}\n' >"$REPO/a.ps1"
git -C "$REPO" add a.ps1
git -C "$REPO" commit -q -m unformatted --no-verify
printf 'function A {\n    get-childitem .\n}\n\nfunction B {\n    get-childitem .\n    get-item .\n}\n' >"$REPO/a.ps1"
git -C "$REPO" add a.ps1
expect "a changed line inside a function is formatted" "0|a.ps1|" "$(check "$REPO")"
expect "untouched lines in the same and another function keep their bytes" \
  "$(printf 'function A {\n    get-childitem .\n}\n\nfunction B {\n    get-childitem .\n    Get-Item .\n}')" "$(git -C "$REPO" show :a.ps1)"

new_repo
mkdir -p "$WORK/mods$n/BenchMod"
printf 'function Get-BenchThing { }\nExport-ModuleMember -Function Get-BenchThing\n' >"$WORK/mods$n/BenchMod/BenchMod.psm1"
printf 'get-childitem .\nget-benchthing\n' >"$REPO/a.ps1"
git -C "$REPO" add a.ps1
sep="$(pwsh -NoProfile -NonInteractive -Command '[IO.Path]::PathSeparator' | tr -d '\r')"
moddir="$WORK/mods$n"
command -v cygpath >/dev/null 2>&1 && moddir="$(cygpath -m "$moddir")"
expect "the test module is discoverable on PSModulePath" "Get-BenchThing" \
  "$(PSModulePath="$moddir$sep${PSModulePath:-}" pwsh -NoProfile -NonInteractive -Command '(Get-Command get-benchthing).Name' | tr -d '\r')"
PSModulePath="$moddir$sep${PSModulePath:-}" check "$REPO" >/dev/null
expect "the formatter resolves commands from pwsh's own modules only, not other modules on PSModulePath" \
  "$(printf 'Get-ChildItem .\nget-benchthing')" "$(git -C "$REPO" show :a.ps1)"

alias_settings() {
  printf "@{ IncludeRules = @('PSAvoidUsingCmdletAliases'); Rules = @{ PSAvoidUsingCmdletAliases = @{ Enable = \$true } } }\n" >"$REPO/PSScriptAnalyzerSettings.psd1"
  git -C "$REPO" add -A
  git -C "$REPO" commit -q -m settings --no-verify
}
NATIVE="$WORK/native-bin"
mkdir -p "$NATIVE"
printf '#!/bin/sh\necho ran >>"%s/native-ran"\n' "$WORK" >"$NATIVE/random"
chmod +x "$NATIVE/random"
cp "$NATIVE/random" "$NATIVE/random.cmd"
new_repo
alias_settings
printf 'random\ngci .\n' >"$REPO/a.ps1"
# shellcheck disable=SC2016
printf 'ran`dom\ngci .\n' >"$REPO/c.ps1"
git -C "$REPO" add a.ps1 c.ps1
PATH="$NATIVE:$PATH" check "$REPO" >/dev/null
# shellcheck disable=SC2016
expect "a program whose name holds a backtick is not rewritten either" \
  "$(printf 'ran`dom\nGet-ChildItem .')" "$(git -C "$REPO" show :c.ps1)"
expect "a program on PATH is not rewritten to the Get- command of the same name" \
  "$(printf 'random\nGet-ChildItem .')" "$(git -C "$REPO" show :a.ps1)"
expect "the program itself never ran" "no" "$([[ -e "$WORK/native-ran" ]] && echo yes || echo no)"
if ! command -v random >/dev/null 2>&1; then
  printf 'random\ngci .\nrandom\n' >"$REPO/b.ps1"
  git -C "$REPO" add b.ps1
  check "$REPO" >/dev/null
  expect "the same name with no such program on PATH is rewritten" "Get-random" "$(git -C "$REPO" show :b.ps1 | head -n 1)"
fi

new_repo
{
  printf 'get-childitem .\n'
  for i in 1 2 3 4; do printf 'function F%d {\n    Get-Date\n}\n' "$i"; done
} >"$REPO/a.ps1"
git -C "$REPO" add a.ps1
git -C "$REPO" commit -q -m functions --no-verify
{
  printf 'get-childitem .\n'
  for i in 1 2 3 4; do
    [[ "$i" == 3 ]] && call=get-item || call=Get-Item
    printf 'function F%d {\n    Get-Date\n    %s .\n}\n' "$i" "$call"
  done
} >"$REPO/a.ps1"
want="$(sed 's/get-item/Get-Item/' "$REPO/a.ps1")"
git -C "$REPO" add a.ps1
check "$REPO" >/dev/null
expect "one misformatted statement among several changed ones is rewritten and nothing else is" "$want" "$(git -C "$REPO" show :a.ps1)"

new_repo
printf "@{ IncludeRules = @('PSUseConsistentIndentation'); Rules = @{ PSUseConsistentIndentation = @{ Enable = \$true; IndentationSize = 4 } } }\n" >"$REPO/PSScriptAnalyzerSettings.psd1"
git -C "$REPO" add -A
git -C "$REPO" commit -q -m settings --no-verify
printf 'Get-Date\n    # note\nif (1) {\nGet-Item .\n}\n' >"$REPO/a.ps1"
git -C "$REPO" add a.ps1
check "$REPO" >/dev/null
expect "added statements and the comment between them are formatted as one block" \
  "$(printf 'Get-Date\n# note\nif (1) {\n    Get-Item .\n}')" "$(git -C "$REPO" show :a.ps1)"

new_repo
printf "@{ Rules = @{ PSPlaceCloseBrace = @{ Enable = \$true; NewLineAfter = \$false }; PSUseConsistentIndentation = @{ Enable = \$true; IndentationSize = 4 }; PSUseCorrectCasing = @{ Enable = \$true }; PSAvoidUsingCmdletAliases = @{ Enable = \$true }; PSAvoidSemicolonsAsLineTerminators = @{ Enable = \$true }; PSAvoidExclaimOperator = @{ Enable = \$true } } }\n" >"$REPO/PSScriptAnalyzerSettings.psd1"
printf 'Get-Date\n' >"$REPO/last.ps1"
printf 'Get-Date\n  get-host\n' >"$REPO/middle.ps1"
printf 'Get-Date\n' >"$REPO/semicolon.ps1"
printf 'if (1) {\n    Get-Date\n}\nelse {\n  get-host\n}\n' >"$REPO/else.ps1"
printf 'Get-Date\n' >"$REPO/longer.ps1"
printf 'Get-Date\n' >"$REPO/two-aliases.ps1"
git -C "$REPO" add -A
git -C "$REPO" commit -q -m settings --no-verify
printf 'Get-Date\n  get-item .\n' >"$REPO/last.ps1"
printf 'Get-Date\n  get-item .\n  get-host\n' >"$REPO/middle.ps1"
printf 'Get-Date\nGet-Item .;\n' >"$REPO/semicolon.ps1"
printf 'if (1) {\n    Get-Date\n      get-item .\n}\nelse {\n  get-host\n}\n' >"$REPO/else.ps1"
printf 'Get-Date\ngci .;\n' >"$REPO/longer.ps1"
printf 'Get-Date\ngci .; gi .;\n' >"$REPO/two-aliases.ps1"
git -C "$REPO" add -A
expect "added lines that one rule shortens before the next rule runs are formatted, not refused" \
  "0|else.ps1 last.ps1 longer.ps1 middle.ps1 semicolon.ps1 two-aliases.ps1|" "$(check "$REPO" | tr '\n' ' ' | sed 's/ |/|/; s/ $//')"
expect "an added indented last line is formatted" "$(printf 'Get-Date\nGet-Item .')" "$(git -C "$REPO" show :last.ps1)"
expect "an added line that gets shorter leaves the line after it alone" \
  "$(printf 'Get-Date\nGet-Item .\n  get-host')" "$(git -C "$REPO" show :middle.ps1)"
expect "an added line that loses its semicolon is formatted" "$(printf 'Get-Date\nGet-Item .')" "$(git -C "$REPO" show :semicolon.ps1)"
expect "an added line that gets shorter inside a block leaves the rest of the statement alone" \
  "$(printf 'if (1) {\n    Get-Date\n    Get-Item .\n}\nelse {\n  get-host\n}')" "$(git -C "$REPO" show :else.ps1)"
expect "an added last line that an alias makes longer gets every later rule, past its old end" \
  "$(printf 'Get-Date\nGet-ChildItem .')" "$(git -C "$REPO" show :longer.ps1)"
expect "two aliases on an added last line are both replaced" \
  "$(printf 'Get-Date\nGet-ChildItem .; Get-Item .')" "$(git -C "$REPO" show :two-aliases.ps1)"

new_repo
printf "@{ Rules = @{
  PSUseConsistentWhitespace = @{ Enable = \$true; CheckPipe = \$true; CheckPipeForRedundantWhitespace = \$true; CheckOpenBrace = \$true; CheckInnerBrace = \$true }
  PSAvoidUsingCmdletAliases = @{ Enable = \$true }
  PSAvoidSemicolonsAsLineTerminators = @{ Enable = \$true }
} }\n" >"$REPO/PSScriptAnalyzerSettings.psd1"
printf 'Get-Date\n' >"$REPO/stuck.ps1"
printf 'Get-Date\n' >"$REPO/tidy.ps1"
git -C "$REPO" add -A
git -C "$REPO" commit -q -m settings --no-verify
printf 'Get-Date\ngci .   |   ?{!$_.a}|%%{$_.b};\n' >"$REPO/stuck.ps1"
printf 'Get-Date\ngci .;\n' >"$REPO/tidy.ps1"
git -C "$REPO" add -A
if (cd "$REPO" && pwsh -NoProfile -NonInteractive -Command 'try { $null = Invoke-Formatter -ScriptDefinition (Get-Content -Raw stuck.ps1) -Settings ./PSScriptAnalyzerSettings.psd1 -Range @(2, 1, 2, 30); exit 1 } catch { exit 0 }' >/dev/null 2>&1); then
  expect "a rule that fails inside the analyzer does not fail the commit, and a notice names it" \
    "0|stuck.ps1 tidy.ps1|NOTICE: stuck.ps1: PSScriptAnalyzer failed on PSUseConsistentWhitespace for lines this commit adds, so that rule did not finish there." \
    "$(check "$REPO" | tr '\n' ' ' | sed 's/ |/|/; s/ $//')"
  expect "every other rule still runs on that line" "$(printf 'Get-Date\nGet-ChildItem .   |   Where-Object{!$_.a}|ForEach-Object{$_.b}')" \
    "$(git -C "$REPO" show :stuck.ps1)"
  expect "the next file is formatted, with no notice of its own" "$(printf 'Get-Date\nGet-ChildItem .')" "$(git -C "$REPO" show :tidy.ps1)"
else
  echo "SKIP: the installed PSScriptAnalyzer formats that line -- failing rule cases skipped"
fi

new_repo
printf "@{ Rules = @{
  PSUseConsistentWhitespace = @{ Enable = \$true }
  PSAvoidUsingCmdletAliases = @{ Enable = \$true }
} }\n" >"$REPO/PSScriptAnalyzerSettings.psd1"
printf 'Get-Date\n' >"$REPO/other.ps1"
printf 'Get-Date\n' >"$REPO/stuck.ps1"
printf 'Get-Date\n' >"$REPO/tidy.ps1"
git -C "$REPO" add -A
git -C "$REPO" commit -q -m settings --no-verify
mkdir -p "$WORK/mods$n/PSScriptAnalyzer"
cat >"$WORK/mods$n/PSScriptAnalyzer/PSScriptAnalyzer.psm1" <<'EOF'
function Invoke-ScriptAnalyzer { }
function Invoke-Formatter {
    [CmdletBinding()]
    param($ScriptDefinition, $Settings, $Range)
    $id = ""
    if ($ScriptDefinition -match "Get-Other") { $id = "OTHER_ERROR" }
    if ($ScriptDefinition -match "Get-Stuck" -and
        ($Settings -isnot [hashtable] -or $Settings.IncludeRules -contains "PSUseConsistentWhitespace")) { $id = "FIX_ERROR" }
    if ($id) {
        $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new(
                [System.InvalidOperationException]::new("fake $id"), $id, "InvalidOperation", $null))
    }
    $ScriptDefinition
}
EOF
moddir="$WORK/mods$n"
command -v cygpath >/dev/null 2>&1 && moddir="$(cygpath -m "$moddir")"
printf 'Get-Date\nGet-Stuck\n' >"$REPO/stuck.ps1"
printf 'Get-Date\nGet-Host\n' >"$REPO/tidy.ps1"
git -C "$REPO" add -A
fake_first="$moddir$sep$(pwsh -NoProfile -NonInteractive -Command '$env:PSModulePath' | tr -d '\r')"
NOTICE="NOTICE: stuck.ps1: PSScriptAnalyzer failed on PSUseConsistentWhitespace for lines this commit adds, so that rule did not finish there."
expect "a skipped rule gives one notice, for its own file, and exit 0" "0||$NOTICE" "$(PSModulePath="$fake_first" check "$REPO")"
printf 'Get-Date\nGet-Other\n' >"$REPO/other.ps1"
git -C "$REPO" add -A
expect "any other error from the formatter still fails the commit, beside a skipped rule" \
  "1||powershell-format: Invoke-Formatter failed under PSScriptAnalyzerSettings.psd1:
other.ps1: fake OTHER_ERROR
$NOTICE" "$(PSModulePath="$fake_first" check "$REPO")"

new_repo
printf "@{ IncludeRules = @('PSUseConsistentWhitespace') }\n" >"$REPO/PSScriptAnalyzerSettings.psd1"
printf 'Get-Date\n' >"$REPO/stuck.ps1"
git -C "$REPO" add -A
git -C "$REPO" commit -q -m include-only --no-verify
printf 'Get-Date\nGet-Stuck\n' >"$REPO/stuck.ps1"
git -C "$REPO" add -A
expect "a throwing rule enabled only through IncludeRules still fails instead of skipping silently" \
  "1||powershell-format: Invoke-Formatter failed under PSScriptAnalyzerSettings.psd1:
stuck.ps1: fake FIX_ERROR" "$(PSModulePath="$fake_first" check "$REPO")"

printf "@{ IncludeRules = @('PSUseConsistentWhitespace', 'PSAvoidUsingCmdletAliases'); Rules = @{ PSAvoidUsingCmdletAliases = @{ Enable = \$true } } }\n" >"$REPO/PSScriptAnalyzerSettings.psd1"
git -C "$REPO" add -A
expect "a throwing IncludeRules rule beside another Rules entry still fails instead of skipping silently" \
  "1||powershell-format: Invoke-Formatter failed under PSScriptAnalyzerSettings.psd1:
stuck.ps1: fake FIX_ERROR" "$(PSModulePath="$fake_first" check "$REPO")"

new_repo
printf "@{ Rules = @{ PSAlignAssignmentStatement = @{ Enable = \$true; CheckHashtable = \$true } } }\n" >"$REPO/PSScriptAnalyzerSettings.psd1"
git -C "$REPO" add -A
git -C "$REPO" commit -q -m settings --no-verify
printf '$s = @{ H = @{ A = 1\n        B = 2 }; M = 3 }\n' >"$REPO/nested.ps1"
git -C "$REPO" add -A
check "$REPO" >/dev/null
expect "a rule that moves the last line right on every pass runs once" \
  "$(printf '$s = @{ H          = @{ A = 1\n        B        = 2 }; M = 3 }')" "$(git -C "$REPO" show :nested.ps1)"

new_repo
printf 'get-childitem .\n' >"$REPO/a.ps1"
ps1="$HERE/psscriptanalyzer.ps1" settings="$REPO/PSScriptAnalyzerSettings.psd1" root="$REPO"
if command -v cygpath >/dev/null 2>&1; then
  ps1="$(cygpath -m "$ps1")" settings="$(cygpath -m "$settings")" root="$(cygpath -m "$root")"
fi
go="$WORK/go$n"
command -v cygpath >/dev/null 2>&1 && go="$(cygpath -m "$go")"
gated_format() {
  (cd "$REPO" && PSSA_GO="$go" PSSA_SETTINGS="$settings" PSSA_REPO_ROOT="$root" \
    pwsh -NoProfile -NonInteractive -File "$ps1" format a.ps1 >/dev/null 2>&1)
}
printf 'go\n' | gated_format
expect "a format run started early rewrites nothing when the go file is absent" "get-childitem ." "$(cat "$REPO/a.ps1")"
: >"$WORK/go$n"
gated_format </dev/null
expect "a format run started early formats once the go file exists, at end of input too" "Get-ChildItem ." "$(cat "$REPO/a.ps1")"

new_repo
printf 'get-childitem .\n$global:foo = 1\n' >"$REPO/a.ps1"
git -C "$REPO" add a.ps1
expect "formatting only: a lint finding on an added line never blocks the format entry" "0|a.ps1|" "$(check "$REPO")"
expect "formatting only: the lint-only rule rewrites nothing" "$(printf 'Get-ChildItem .\n$global:foo = 1')" "$(cat "$REPO/a.ps1")"

new_repo
printf 'get-childitem .\n' >"$REPO/a.ps1"
git -C "$REPO" add a.ps1
printf 'get-childitem .\nget-date\n' >"$REPO/a.ps1"
expect "a partly staged file is refused with the contract line" "1||a.ps1: partly staged; format it or stage it fully, then commit" "$(check "$REPO")"
expect "a refused file is left byte for byte" "$(printf 'get-childitem .\nget-date')" "$(cat "$REPO/a.ps1")"
expect "a refused file's index entry is left byte for byte" "get-childitem ." "$(git -C "$REPO" show :a.ps1)"

DRIFT='config differs between the index and the work tree; stage it or restore it, then commit'
new_repo
printf 'get-childitem .\n' >"$REPO/a.ps1"
git -C "$REPO" add a.ps1
rm "$REPO/PSScriptAnalyzerSettings.psd1"
expect "a settings file deleted from the work tree refuses the commit, naming it" "1||PSScriptAnalyzerSettings.psd1: $DRIFT" "$(check "$REPO")"
expect "the refused file is left as it was" "get-childitem ." "$(cat "$REPO/a.ps1")"

new_repo
printf 'get-childitem .\n' >"$REPO/a.ps1"
git -C "$REPO" add a.ps1
printf '@{}\n' >"$REPO/PSScriptAnalyzerSettings.psd1"
expect "a settings file edited after staging refuses the commit" "1||PSScriptAnalyzerSettings.psd1: $DRIFT" "$(check "$REPO")"

new_repo
printf 'get-childitem .\n' >"$REPO/a.ps1"
printf 'notes\n' >"$REPO/notes.md"
git -C "$REPO" add a.ps1 notes.md
printf 'notes\nmore unstaged\n' >"$REPO/notes.md"
expect "a partly staged file that is not PowerShell does not refuse the commit" "0|a.ps1|" "$(check "$REPO")"

new_repo
mkdir -p "$REPO/scripts"
printf 'get-childitem .\n' >"$REPO/scripts/gone.ps1"
printf 'get-childitem .\n' >"$REPO/a.ps1"
git -C "$REPO" add scripts/gone.ps1 a.ps1
rm -r "$REPO/scripts"
expect "staged then deleted: the present file is still rewritten" "0|a.ps1|" "$(check "$REPO")"
expect "staged then deleted: the file is not recreated" "no" "$([[ -e "$REPO/scripts/gone.ps1" ]] && echo yes || echo no)"
expect "staged then deleted: the index keeps its bytes" "get-childitem ." "$(git -C "$REPO" show :scripts/gone.ps1)"

new_repo NONE
printf 'get-childitem .\n' >"$REPO/a.ps1"
git -C "$REPO" add a.ps1
expect "no settings file: the file is not touched and the entry passes" "0||" "$(check "$REPO")"
expect "no settings file: bytes are as written" "get-childitem ." "$(cat "$REPO/a.ps1")"

new_repo
mkdir -p "$REPO/src/deep"
printf 'get-childitem .\n' >"$REPO/src/deep/b.psm1"
printf '@{\n    Severity = @("Error")\n}\n' >"$REPO/src/deep/c.psd1"
git -C "$REPO" add src
expect "the settings file above a nested file governs it, for .psm1 and .psd1 too" "0|src/deep/b.psm1|" "$(check "$REPO")"

new_repo NONE
mkdir -p "$REPO/mod"
printf "@{ IncludeRules = @('PSUseCorrectCasing'); Rules = @{ PSUseCorrectCasing = @{ Enable = \$true } } }\n" >"$REPO/mod/PSScriptAnalyzerSettings.psd1"
git -C "$REPO" add mod
git -C "$REPO" commit -q -m mod --no-verify
printf 'get-childitem .\n' >"$REPO/mod/x.ps1"
printf 'get-childitem .\n' >"$REPO/top.ps1"
git -C "$REPO" add mod/x.ps1 top.ps1
expect "a nested settings file governs only its own subtree" "0|mod/x.ps1|" "$(check "$REPO")"
expect "a file above the nested settings is untouched" "get-childitem ." "$(cat "$REPO/top.ps1")"

new_repo
mkdir -p "$REPO/mod"
printf '%s\n' "$SETTINGS_BODY" >"$REPO/mod/PSScriptAnalyzerSettings.psd1"
git -C "$REPO" add mod
git -C "$REPO" commit -q -m mod --no-verify
printf 'get-childitem .\n' >"$REPO/mod/x.ps1"
printf 'get-childitem .\n' >"$REPO/top.ps1"
git -C "$REPO" add mod/x.ps1 top.ps1
check "$REPO" >/dev/null
expect "two settings groups: the root group's file is formatted and restaged" "Get-ChildItem ." "$(git -C "$REPO" show :top.ps1)"
expect "two settings groups: the nested group's file is formatted and restaged" "Get-ChildItem ." "$(git -C "$REPO" show :mod/x.ps1)"

new_repo
mkdir -p "$REPO/.githooks/powershell-format"
printf 'get-childitem .\n' >"$REPO/.githooks/powershell-format/copy.ps1"
git -C "$REPO" add -f .githooks/powershell-format/copy.ps1
expect "an installed copy under .githooks/ is skipped" "0||" "$(check "$REPO")"
mkdir -p "$REPO/sub/.githooks"
printf 'get-childitem .\n' >"$REPO/sub/.githooks/nested.ps1"
git -C "$REPO" add -f sub/.githooks/nested.ps1
expect "only the root .githooks/ is skipped: a nested one is formatted" "0|sub/.githooks/nested.ps1|" "$(check "$REPO")"

new_repo
printf '\xEF\xBB\xBFget-childitem .\n' >"$REPO/bom.ps1"
git -C "$REPO" add bom.ps1
check "$REPO" >/dev/null
expect "a UTF-8 BOM survives the rewrite" "efbbbf476574" "$(head -c 6 "$REPO/bom.ps1" | od -An -tx1 | tr -d ' \n')"

new_repo
printf 'write-output "\xE9"\n' >"$REPO/ansi.ps1"
git -C "$REPO" add ansi.ps1
before="$(od -An -tx1 <"$REPO/ansi.ps1" | tr -d ' \n')"
expect "a legacy ANSI file is skipped without a message" "0||" "$(check "$REPO")"
expect "a legacy ANSI file keeps its bytes" "$before" "$(od -An -tx1 <"$REPO/ansi.ps1" | tr -d ' \n')"

new_repo
for name in '-lead.ps1' 'a b.ps1' '$(touch pwned).ps1' 'x;touch pwned2.ps1'; do
  printf 'get-childitem .\n' >"$REPO/$name"
done
git -C "$REPO" add -- '-lead.ps1' 'a b.ps1' '$(touch pwned).ps1' 'x;touch pwned2.ps1'
check "$REPO" >/dev/null
got=""
for name in '-lead.ps1' 'a b.ps1' '$(touch pwned).ps1' 'x;touch pwned2.ps1'; do
  got+="$(cat "$REPO/$name")|"
done
expect "crafted file names are formatted as files" "Get-ChildItem .|Get-ChildItem .|Get-ChildItem .|Get-ChildItem .|" "$got"
expect "a crafted file name ran nothing" "no" "$([[ -e "$REPO/pwned" || -e "$REPO/pwned2.ps1" || -e "$REPO/pwned2" ]] && echo yes || echo no)"

new_repo
printf 'get-childitem .\n' >"$REPO/a.ps1"
expect "--worktree: the format entry does nothing" "0||" "$(check "$REPO" --worktree)"
expect "--worktree: the file keeps its bytes" "get-childitem ." "$(cat "$REPO/a.ps1")"

NOPWSH="$WORK/nopwsh"
mkdir -p "$NOPWSH"
for t in git bash sh sed awk cat mktemp rm dirname grep tr; do
  ln -s "$(real_tool::path "$t")" "$NOPWSH/$t"
done
INSTALL_HINT='see https://learn.microsoft.com/powershell/scripting/install/installing-powershell'
new_repo
printf 'get-childitem .\n' >"$REPO/a.ps1"
git -C "$REPO" add a.ps1
out="$(cd "$REPO" && CLAUDECODE=1 PATH="$NOPWSH" bash "$CHECK" 2>&1)"
expect "missing pwsh: an agent fails with the install command and the skip key" \
  "1|FAIL: pwsh missing. Install: $INSTALL_HINT
To skip only while pwsh is missing: git -c checks.skipmissing=pwsh commit ..." "$?|$out"
out="$(cd "$REPO" && PATH="$NOPWSH" bash "$CHECK" 2>&1)"
expect "missing pwsh: a person gets a notice and exit 0" "0|NOTICE: pwsh missing, so this check did not run. Install: $INSTALL_HINT" "$?|$out"
git -C "$REPO" config checks.skipmissing pwsh
out="$(cd "$REPO" && CLAUDECODE=1 PATH="$NOPWSH" bash "$CHECK" 2>&1)"
rc=$?
git -C "$REPO" config --unset checks.skipmissing
expect "missing pwsh named in checks.skipmissing: skipped with a line, exit 0" "0|SKIPPED: pwsh (missing)" "$rc|$out"

STUB="$WORK/stub"
mkdir -p "$STUB"
printf '#!/usr/bin/env bash\nexit 3\n' >"$STUB/pwsh"
chmod +x "$STUB/pwsh"
INSTALL_MOD='pwsh -Command Install-Module PSScriptAnalyzer -Scope CurrentUser'
out="$(cd "$REPO" && CLAUDECODE=1 PATH="$STUB:$PATH" bash "$CHECK" 2>&1)"
expect "missing module: an agent fails with the install command" \
  "1|FAIL: PSScriptAnalyzer missing. Install: $INSTALL_MOD
To skip only while PSScriptAnalyzer is missing: git -c checks.skipmissing=PSScriptAnalyzer commit ..." "$?|$out"
out="$(cd "$REPO" && PATH="$STUB:$PATH" bash "$CHECK" 2>&1)"
expect "missing module: a person gets a notice and exit 0" "0|NOTICE: PSScriptAnalyzer missing, so this check did not run. Install: $INSTALL_MOD" "$?|$out"
git -C "$REPO" config checks.skipmissing PSScriptAnalyzer
out="$(cd "$REPO" && CLAUDECODE=1 PATH="$STUB:$PATH" bash "$CHECK" 2>&1)"
rc=$?
git -C "$REPO" config --unset checks.skipmissing
expect "missing module named in checks.skipmissing: skipped with a line, exit 0" "0|SKIPPED: PSScriptAnalyzer (missing)" "$rc|$out"
expect "missing module: the file is untouched" "get-childitem ." "$(cat "$REPO/a.ps1")"

printf '#!/usr/bin/env bash\necho "PSSA_ERROR a.ps1: boom"\nexit 4\n' >"$STUB/pwsh"
out="$(cd "$REPO" && PATH="$STUB:$PATH" bash "$CHECK" 2>&1)"
expect "a formatter error fails the entry and shows the error" "1|powershell-format: Invoke-Formatter failed under PSScriptAnalyzerSettings.psd1:
a.ps1: boom" "$?|$out"

cat >"$STUB/pwsh" <<EOF
#!/usr/bin/env bash
IFS= read -r _
state=refused
[[ -f "\$PSSA_GO" ]] && state=go
[[ -f "\$PSSA_GO" && -s "\$PSSA_RANGES" ]] && state=go-with-ranges
printf '%s\n' "\$state" >"$STUB/seen"
EOF
rm -f "$STUB/seen"
(cd "$REPO" && PATH="$STUB:$PATH" bash "$CHECK" >/dev/null 2>&1)
expect "the early-started pwsh is let through only after the changed lines are listed" "0|go-with-ranges" "$?|$(cat "$STUB/seen")"
printf 'get-childitem .\nget-date\n' >"$REPO/a.ps1"
rm -f "$STUB/seen"
(cd "$REPO" && PATH="$STUB:$PATH" bash "$CHECK" >/dev/null 2>&1)
expect "a partly staged refusal never lets the early-started pwsh through" "1|refused" "$?|$(cat "$STUB/seen")"
git -C "$REPO" checkout -q -- a.ps1

new_repo NONE
mkdir -p "$REPO/rules"
cat >"$REPO/rules/CleanRules.psm1" <<'EOF'
function Measure-AlwaysClean {
    [CmdletBinding()]
    [OutputType('Microsoft.Windows.PowerShell.ScriptAnalyzer.Generic.DiagnosticRecord[]')]
    param(
        [Parameter(Mandatory = $true)]
        [System.Management.Automation.Language.ScriptBlockAst]$ScriptBlockAst
    )
    return
}
Export-ModuleMember -Function Measure-AlwaysClean
EOF
cat >"$REPO/PSScriptAnalyzerSettings.psd1" <<'EOF'
@{
    CustomRulePath = './rules/CleanRules.psm1'
    IncludeRules = @('PSUseCorrectCasing', 'Measure-AlwaysClean')
    Rules = @{ PSUseCorrectCasing = @{ Enable = $true } }
}
EOF
git -C "$REPO" add -A
git -C "$REPO" commit -q -m rules --no-verify
DATA="$WORK/plugin-data"
printf 'get-childitem .\n' >"$REPO/crp.ps1"
git -C "$REPO" add crp.ps1
out="$(cd "$REPO" && CLAUDE_PLUGIN_DATA="$DATA" CLAUDECODE=1 bash "$CHECK" 2>&1)"
expect "unapproved CustomRulePath, agent commit: skipped with the verdict" "0" "$?"
expect "unapproved CustomRulePath: the file is untouched" "get-childitem ." "$(cat "$REPO/crp.ps1")"
expect "an agent is told the verdict and never the approval command" \
  "powershell-format trust gate: formatting skipped for files under PSScriptAnalyzerSettings.psd1; it loads repository rule modules and is not approved. Approval is the user's." "$out"
out="$(cd "$REPO" && CLAUDE_PLUGIN_DATA="$DATA" bash "$CHECK" 2>&1)"
marker="$(printf '%s' "$out" | sed -n "s/.*mkdir -p '\([^']*\)'.*/\1/p")"
expect "the approval store is the git directory even when CLAUDE_PLUGIN_DATA names another" "yes" "$([[ -n "$marker" && "$marker" == "$REPO"/.git/powershell-format/trust-approvals/pssa-* ]] && echo yes)"
hash() { sha256sum "$1" | cut -d' ' -f1 | tr a-f A-F; }
sig="$(printf '%s\n%s\t%s\n%s\t%s\n' "$REPO" "$REPO/PSScriptAnalyzerSettings.psd1" "$(hash "$REPO/PSScriptAnalyzerSettings.psd1")" \
  "$REPO/rules/CleanRules.psm1" "$(hash "$REPO/rules/CleanRules.psm1")" | sha256sum | cut -d' ' -f1)"
expect "the approval marker is unchanged from the earlier entry's" "$REPO/.git/powershell-format/trust-approvals/pssa-$sig" "$marker"
mkdir -p "$marker"
expect "an approved state is rewritten" "0|crp.ps1|" "$(check "$REPO")"
expect "the approved rewrite landed" "Get-ChildItem ." "$(cat "$REPO/crp.ps1")"
printf '# unreviewed revision\n' >>"$REPO/rules/CleanRules.psm1"
printf 'get-childitem .\n' >"$REPO/crp2.ps1"
git -C "$REPO" add crp2.ps1
(cd "$REPO" && CLAUDECODE=1 bash "$CHECK" >/dev/null 2>&1)
expect "a changed rule module revokes the approval" "get-childitem ." "$(cat "$REPO/crp2.ps1")"

new_repo
expect "--resolve: the repository row names the adapter, its tool and the settings file" \
  "powershell-format	format	adapter:psscriptanalyzer	pwsh	yes	config PSScriptAnalyzerSettings.psd1; binary pwsh on PATH" \
  "$(cd "$REPO" && sh "$CHECK" --resolve)"
new_repo NONE
mkdir -p "$REPO/mod" "$REPO/.claude/ecosystems"
printf '@{}\n' >"$REPO/mod/PSScriptAnalyzerSettings.psd1"
git -C "$REPO" add mod
expect "--resolve <path>: one row per file, naming the settings file that governs it or why none does" \
  "powershell-format	format	adapter:psscriptanalyzer	pwsh	yes	config mod/PSScriptAnalyzerSettings.psd1; binary pwsh on PATH
powershell-format	format	none		n/a	" \
  "$(cd "$REPO" && sh "$CHECK" --resolve mod/x.ps1 top.ps1)"
expect "--resolve: a tracked nested settings file is the repository row" \
  "powershell-format	format	adapter:psscriptanalyzer	pwsh	yes	config mod/PSScriptAnalyzerSettings.psd1; binary pwsh on PATH" \
  "$(cd "$REPO" && sh "$CHECK" --resolve)"
new_repo NONE
mkdir -p "$REPO/.claude/ecosystems"
printf 'globs: ["*.ps1"]\nfix-cmd: "touch ran-record <files>"\n' >"$REPO/.claude/ecosystems/powershell.yaml"
printf 'get-childitem .\n' >"$REPO/a.ps1"
git -C "$REPO" add a.ps1
expect "--resolve: no settings file, and a record the hooks never run" \
  "powershell-format	format	none		n/a	no PSScriptAnalyzerSettings.psd1; the powershell record is not run by hooks; /toolchain:lint and /toolchain:check run it" \
  "$(cd "$REPO" && sh "$CHECK" --resolve)"
expect "a record with no settings file runs nothing at commit" "0||" "$(check "$REPO")"
expect "the record's command never ran" "no" "$([[ -e "$REPO/ran-record" ]] && echo yes || echo no)"

new_repo
INSTALL="$PLUGIN/lib/git-hooks/install.mjs"
status="$(node "$INSTALL" copy --scope local --repo "$REPO")"
expect "the vendored installer installs the format entry alone" '[{"entry":"format","status":"installed"}]' "$status"
expect "the installed format copy carries the stamp on line 2" yes \
  "$(grep -qE '^# powershell-format format sha256:[0-9a-f]{64}$' < <(sed -n 2p "$REPO/.git/hooks/powershell-format/format.sh") && echo yes)"
expect "the adapter assets are installed beside the scripts" yes \
  "$([[ -f "$REPO/.git/hooks/powershell-format/psscriptanalyzer.ps1" && -f "$REPO/.git/hooks/powershell-format/adapters.sh" && -f "$REPO/.git/hooks/powershell-format/resolve-tool.sh" ]] && echo yes)"
printf 'get-childitem .\n' >"$REPO/a.ps1"
git -C "$REPO" add a.ps1
git -C "$REPO" commit -q -m format >/dev/null 2>&1
expect "git commit runs the entries and succeeds" "0" "$?"
expect "the commit holds the formatted bytes" "Get-ChildItem ." "$(git -C "$REPO" show HEAD:a.ps1)"
expect "the work tree matches the commit" "" "$(git -C "$REPO" status --porcelain)"
printf 'Get-ChildItem .\n$global:foo = 1\n' >"$REPO/a.ps1"
git -C "$REPO" add a.ps1
git -C "$REPO" commit -q -m finding >/dev/null 2>&1
expect "a lint finding on an added line no longer blocks the commit" "0" "$?"
expect "verify reports the format entry ok after the install" "ok	format" "$(node "$INSTALL" verify --repo "$REPO")"

new_repo
git -C "$REPO" config checks.powershell-format.powershell-check.declined true
expect "a powershell-check decline carries to format" "declined" \
  "$(node "$INSTALL" verify --repo "$REPO" | cut -f1 | paste -sd, -)"

printf 'C:\\134 %s 9p rw 0 0\n/dev/sdc / ext4 rw 0 0\n' "$WORK/win" >"$WORK/mounts"
pwshdir="$(dirname "$(command -v pwsh)")"
expect "pwsh runs without PATH entries on a 9p mount" "$WORK/ext:$WORK/winx:$pwshdir|$(command -v pwsh)" \
  "$(PATH="$WORK/win/bin:$WORK/ext:$WORK/win:$WORK/winx:$pwshdir" PSF_MOUNTS="$WORK/mounts" RT_BIN=pwsh "$BASH" -c \
    '. "$1/adapters.sh"; psf__path_without_9p; printf "%s|%s" "$PSF_PATH" "$PSF_BIN"' _ "$HERE")"

echo "format: $PASS passed, $FAIL failed"
((FAIL == 0))
