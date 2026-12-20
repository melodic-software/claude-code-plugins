#!/usr/bin/env bash
# test-scope: plugins/powershell-format/git-hooks/lefthook-remote.yml plugins/powershell-format/git-hooks/entries.json plugins/powershell-format/lib/git-hooks/install.mjs plugins/powershell-format/git-hooks/format.sh plugins/powershell-format/git-hooks/lint.sh .lefthook/*/powershell-format-* .lefthook/remote-entry.sh lefthook-remote.yml lib/git-hooks/lefthook-remote-harness.sh .github/scripts/pr-require-checks/install-lefthook.sh
# test-scope: plugins/powershell-format/.claude-plugin/plugin.json plugins/powershell-format/git-hooks/adapters.sh plugins/powershell-format/git-hooks/psscriptanalyzer.ps1 plugins/powershell-format/prerequisites.json
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_repo_root="$HERE"
while [[ -n "$_repo_root" && ! -f "$_repo_root/.claude-plugin/marketplace.json" ]]; do _repo_root="${_repo_root%/*}"; done
# shellcheck source=lib/git-hooks/lefthook-remote-harness.sh
. "$_repo_root/lib/git-hooks/lefthook-remote-harness.sh"
unset _repo_root

lr_static
lr_e2e_start || lr_done
lr_require_tools pwsh

printf '%s\n' "@{
    IncludeRules = @('PSUseCorrectCasing', 'PSAvoidGlobalVars')
    Rules = @{ PSUseCorrectCasing = @{ Enable = \$true } }
}" >"$REPO/PSScriptAnalyzerSettings.psd1"
git -C "$REPO" add -A
lr_commit config
lr_expect_pass "a commit of the opting-in config passes"

printf 'get-childitem .\n' >"$REPO/a.ps1"
git -C "$REPO" add a.ps1
lr_commit format
lr_expect_pass "format: a staged unformatted file commits"
job_state() {
  printf '%s\n' "$LR_ERR" >"$WORK/job-state.out"
  # https://github.com/evilmartians/lefthook/pull/1689
  grep -qv -e 'skip' -e '○' < <(grep 'powershell-format-remote-format' "$WORK/job-state.out") && echo ran || echo skipped
}
expect "a commit with a PowerShell file runs the format job" ran "$(job_state)"
expect "format: the committed file is the formatted one" $'Get-ChildItem .' "$(git -C "$REPO" show HEAD:a.ps1)"
lr_skip_keeps powershell-format-remote-format b.ps1 $'get-childitem .\n'

printf 'notes\n' >"$REPO/notes.txt"
git -C "$REPO" add notes.txt
lr_commit no-powershell
lr_expect_pass "a commit with no PowerShell file passes"
expect "a commit with no PowerShell file skips the format job" skipped "$(job_state)"

# shellcheck disable=SC2016 # a PowerShell variable, not a substitution
printf 'Get-ChildItem .\n$global:foo = 1\n' >"$REPO/c.ps1"
git -C "$REPO" add c.ps1
lr_commit lint
lr_expect_pass "a lint finding on an added line does not block: lint runs in CI and at the end of a turn"

printf 'Get-ChildItem .\n' >"$REPO/d.ps1"
git -C "$REPO" add d.ps1
lr_commit clean
lr_expect_pass "a clean file passes"

lr_done
