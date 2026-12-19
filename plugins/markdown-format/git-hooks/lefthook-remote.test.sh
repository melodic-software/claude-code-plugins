#!/usr/bin/env bash
# test-scope: plugins/markdown-format/git-hooks/lefthook-remote.yml plugins/markdown-format/git-hooks/entries.json plugins/markdown-format/lib/git-hooks/install.mjs plugins/markdown-format/git-hooks/format.sh plugins/markdown-format/git-hooks/markdown-lint.sh .lefthook/*/markdown-format-* .lefthook/remote-entry.sh lefthook-remote.yml lib/git-hooks/lefthook-remote-harness.sh .github/scripts/pr-require-checks/install-lefthook.sh
# test-scope: plugins/markdown-format/.claude-plugin/plugin.json plugins/markdown-format/git-hooks/adapters.sh plugins/markdown-format/git-hooks/markdown-gates.sh plugins/markdown-format/prerequisites.json
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_repo_root="$HERE"
while [[ -n "$_repo_root" && ! -f "$_repo_root/.claude-plugin/marketplace.json" ]]; do _repo_root="${_repo_root%/*}"; done
# shellcheck source=lib/git-hooks/lefthook-remote-harness.sh
. "$_repo_root/lib/git-hooks/lefthook-remote-harness.sh"
unset _repo_root

lr_static
lr_e2e_start || lr_done
lr_require_tools markdownlint-cli2

printf '{ "config": { "default": true, "MD013": false } }\n' >"$REPO/.markdownlint-cli2.jsonc"
git -C "$REPO" add -A
lr_commit config
lr_expect_pass "a commit of the opting-in config passes"

printf '# T\n\ntrailing   \n' >"$REPO/a.md"
git -C "$REPO" add a.md
lr_commit format
lr_expect_pass "format: a staged unformatted file commits"
expect "format: the committed file is the formatted one" $'# T\n\ntrailing' "$(git -C "$REPO" show HEAD:a.md)"
lr_skip_keeps markdown-format-remote-format b.md $'# T\n\ntrailing   \n'

printf '# T\n\n<b>x</b>\n' >"$REPO/c.md"
git -C "$REPO" add c.md
lr_commit lint
lr_expect_block "a finding format cannot fix, on an added line, blocks the format job" markdown-format-remote-format 'c\.md:3: MD033/no-inline-html'
lr_skip pre-commit markdown-format-remote-format commit

printf '# D\n\ntext\n' >"$REPO/d.md"
git -C "$REPO" add d.md
lr_commit clean
lr_expect_pass "a clean file passes"

printf 'pre-commit:\n  parallel: true\n' >>"$REPO/lefthook.yml"
git -C "$REPO" add lefthook.yml
lr_commit parallel
lr_expect_pass "parallel: true: a commit of the consumer config passes"
expect "parallel: true: the consumer's merged pre-commit sets it" yes "$(grep -q 'parallel: true' < <(cd "$REPO" && lefthook dump 2>/dev/null) && echo yes)"

printf '# P\n\nparallel   \n' >"$REPO/p.md"
git -C "$REPO" add p.md
lr_commit parallel-format
lr_expect_pass "parallel: true: a finding format fixes does not block"
expect "parallel: true: the committed file is the formatted one" $'# P\n\nparallel' "$(git -C "$REPO" show HEAD:p.md)"

printf '# Q\n\n<b>x</b>\n' >"$REPO/q.md"
git -C "$REPO" add q.md
lr_commit parallel-lint
lr_expect_block "parallel: true: a finding format cannot fix still blocks" markdown-format-remote-format 'q\.md:3: MD033/no-inline-html'

lr_done
