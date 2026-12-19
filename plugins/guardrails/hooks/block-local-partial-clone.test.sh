#!/usr/bin/env bash

# shellcheck disable=SC2016  # command strings are literal test input, never expanded here
# test-scope: plugins/guardrails/hooks/hooks.json plugins/guardrails/.claude-plugin/plugin.json
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GUARD_UNDER_TEST="$HOOK_DIR/block-local-partial-clone.sh"
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
jq_crlf_free
unset CLAUDE_PLUGIN_OPTION_BLOCK_LOCAL_PARTIAL_CLONE_ENABLED

FIX_SHOW='git -C <repo> show <ref>:<path>'
FIX_CONFIG='git -C <repo> config --get <key>'
FIX_UNFILTERED='without --filter'
FIX_FORGE='https:// or ssh://'

refused_filtered() {
  local label="$1" command="$2" via
  shift 2
  for via in direct dispatched; do
    guard_invoke --via "$via" --command "$command" --cwd /srv/work/elsewhere "$@"
    assert_exit "$label ($via)" 2 "$GUARD_RC" "$GUARD_ERR"
    assert_contains "$label ($via): names git show" "$GUARD_ERR" "$FIX_SHOW"
    assert_contains "$label ($via): names git config --get" "$GUARD_ERR" "$FIX_CONFIG"
    assert_contains "$label ($via): names an unfiltered clone" "$GUARD_ERR" "$FIX_UNFILTERED"
  done
}

refused_source() {
  local label="$1" command="$2" via
  shift 2
  for via in direct dispatched; do
    guard_invoke --via "$via" --command "$command" --cwd "$TEST_TMPDIR" "$@"
    assert_exit "$label ($via)" 2 "$GUARD_RC" "$GUARD_ERR"
    assert_contains "$label ($via): names the forge URL" "$GUARD_ERR" "$FIX_FORGE"
    assert_contains "$label ($via): names git show" "$GUARD_ERR" "$FIX_SHOW"
  done
}

allowed() {
  local label="$1" command="$2"
  shift 2
  expect_both "$label" 0 --command "$command" --cwd "$TEST_TMPDIR" "$@"
}

refused_filtered "the incident command: file:// URL" \
  'git clone -q --filter=blob:none --no-checkout file://$R $T/c'
refused_filtered "file:// URL with a literal path" \
  'git clone --filter=blob:none file:///srv/work/repo /tmp/c'
refused_filtered "absolute path" 'git clone --filter=blob:none /srv/work/repo /tmp/c'
refused_filtered "relative path with ../" 'git clone --filter=blob:none ../repo c'
refused_filtered "relative path with ./" 'git clone --filter=tree:0 ./repo c'
refused_filtered "bare relative path" 'git clone --filter=blob:none repo c'
refused_filtered "home path" 'git clone --filter=blob:none ~/repos/repo c'
refused_filtered "variable path" 'git clone --filter=blob:none $R/sub c'
refused_filtered "-c options in front" \
  'git -c core.pager=cat -c fetch.negotiationAlgorithm=noop clone --filter=blob:none /srv/work/repo c'
refused_filtered "-C in front" 'git -C /srv/work clone --filter=blob:none ./repo c'
refused_filtered "--filter as a separate word" 'git clone --filter blob:none /srv/work/repo c'
refused_filtered "options with values before the source" \
  'git clone --depth 1 -b main --origin up --filter=blob:none /srv/work/repo c'
refused_filtered "abbreviated --filt=" 'git clone --filt=blob:none /srv/work/repo c'
refused_filtered "abbreviated --fil as a separate word" 'git clone --fil blob:none /srv/work/repo c'
refused_filtered "two-letter abbreviation --fi=" 'git clone --fi=blob:none /srv/work/repo /tmp/c'
refused_filtered "one-letter abbreviation --f= on clone" 'git clone --f=blob:none /srv/work/repo /tmp/c'
refused_filtered "fetch -u before --filter" 'git fetch -u --filter=blob:none /srv/work/repo'
refused_filtered "fetch -qu cluster before --filter" 'git fetch -qu --filter=blob:none /srv/work/repo'
refused_filtered "source after --" 'git clone --filter=blob:none -- /srv/work/repo c'
refused_filtered "later in a && chain" 'mkdir -p /tmp/x && git clone --filter=blob:none /srv/work/repo /tmp/x/c'
refused_filtered "inside bash -c" "bash -c 'git clone --filter=blob:none /srv/work/repo c'"
refused_filtered "git by path" '/usr/bin/git clone --filter=blob:none /srv/work/repo c'
refused_filtered "after an env prefix" 'GIT_TRACE=0 git clone --filter=blob:none /srv/work/repo c'
refused_filtered "fetch with a file:// URL" 'git fetch --filter=blob:none file:///srv/work/repo main'
refused_filtered "fetch with an absolute path" 'git -C /srv/work/c fetch --filter=blob:none /srv/work/repo'
refused_filtered "fetch with a relative path" 'git fetch --filter=blob:none ../repo main'

allowed "filtered clone of an https URL" \
  'git clone --filter=blob:none https://github.com/octo/repo.git /tmp/c'
allowed "filtered clone of an ssh URL" 'git clone --filter=blob:none ssh://git@github.com/octo/repo.git c'
allowed "filtered clone of an scp-style ssh source" 'git clone --filter=blob:none git@github.com:octo/repo.git c'
allowed "filtered clone of a URL with a local --reference" \
  'git clone --filter=blob:none --reference /srv/work/repo https://github.com/octo/repo.git c'
allowed "filtered clone of a URL after an abbreviated --refer holding a local path" \
  'git clone --filter=blob:none --refer /srv/work/repo https://github.com/octo/repo.git c'
allowed "filtered clone of an scp-style source with a variable host" \
  'git clone --filter=blob:none "git@$GH_HOST:octo/repo.git" c'
allowed "filtered clone of a URL after a clustered -qb value" \
  'git clone -qb main --filter=blob:none https://github.com/octo/repo.git c'
allowed "filtered clone with --recurse-submodules before a URL source" \
  'git clone --filter=blob:none --recurse-submodules https://github.com/octo/repo.git /tmp/c'
allowed "fetch with --tags before a remote name" 'git fetch --t origin main'
allowed "filtered clone of a variable URL" 'git clone --filter=blob:none "$URL" c'
allowed "unfiltered clone of a local path" 'git clone /srv/work/repo /tmp/c'
allowed "unfiltered clone of a file:// URL" 'git clone --no-checkout file:///srv/work/repo /tmp/c'
allowed "--no-filter after --filter" 'git clone --filter=blob:none --no-filter /srv/work/repo c'
allowed "filtered fetch from a remote name" 'git fetch --filter=blob:none origin main'
allowed "filtered fetch with no repository" 'git fetch --filter=blob:none'
allowed "filtered fetch of an https URL" 'git fetch --filter=blob:none https://github.com/octo/repo.git main'
allowed "the text in an echo" 'echo git clone --filter=blob:none /srv/work/repo c'
allowed "the read the reason names" 'git -C /srv/work/repo show origin/main:AGENTS.md'
allowed "worktree add" 'git -C /srv/work/repo worktree add /tmp/wt origin/main'
allowed "PowerShell tool" 'git clone --filter=blob:none C:/work/repo c' --tool PowerShell

GIT_ID=(env GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid
  GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid)
make_repo() {
  git init -q "$1"
  "${GIT_ID[@]}" git -C "$1" commit -q --allow-empty -m init
}
make_repo "$TEST_TMPDIR/full"
make_repo "$TEST_TMPDIR/partial"
git -C "$TEST_TMPDIR/partial" config remote.origin.promisor true
git -C "$TEST_TMPDIR/partial" config remote.origin.partialclonefilter blob:none
make_repo "$TEST_TMPDIR/shallow"
git -C "$TEST_TMPDIR/shallow" rev-parse HEAD >"$TEST_TMPDIR/shallow/.git/shallow"
make_repo "$TEST_TMPDIR/not-promisor"
git -C "$TEST_TMPDIR/not-promisor" config remote.origin.promisor false

refused_source "unfiltered clone of a local partial clone" "git clone $TEST_TMPDIR/partial c"
refused_source "unfiltered clone of a local partial clone by file:// URL" \
  "git clone --no-checkout file://$TEST_TMPDIR/partial c"
refused_source "unfiltered clone of a local partial clone by relative path" "git clone ./partial c"
refused_source "unfiltered clone of a local shallow clone" "git clone $TEST_TMPDIR/shallow c"
refused_source "fetch from a local partial clone" "git -C $TEST_TMPDIR/full fetch $TEST_TMPDIR/partial"
git init -q --bare "$TEST_TMPDIR/bare-partial.git"
git --git-dir="$TEST_TMPDIR/bare-partial.git" config remote.origin.promisor true
make_repo "$TEST_TMPDIR/ext-partial"
git -C "$TEST_TMPDIR/ext-partial" config core.repositoryformatversion 1
git -C "$TEST_TMPDIR/ext-partial" config extensions.partialClone origin
make_repo "$TEST_TMPDIR/promisor-subsection"
git -C "$TEST_TMPDIR/promisor-subsection" config 'remote.a true b.promisor' false

refused_source "unfiltered clone of a bare partial repository" "git clone $TEST_TMPDIR/bare-partial.git c"
refused_source "unfiltered clone of a repository with only extensions.partialClone" \
  "git clone $TEST_TMPDIR/ext-partial c"
refused_source "relative source resolved against -C" "git -C $TEST_TMPDIR clone ./partial c" --cwd /srv/work/elsewhere
refused_source "relative source after a clustered -qb value" "git clone -qb main ./partial c"
refused_source "--recurse-submodules before a local partial source" \
  "git clone --recurse-submodules $TEST_TMPDIR/partial c"
refused_source "fetch -u before a local partial source" \
  "git -C $TEST_TMPDIR/full fetch -u $TEST_TMPDIR/partial main"
refused_source "fetch --t abbreviating --tags before a local partial source" \
  "git -C $TEST_TMPDIR/full fetch --t $TEST_TMPDIR/partial main"
refused_filtered "filtered clone of a full local repository" "git clone --filter=blob:none $TEST_TMPDIR/full c"

allowed "unfiltered clone of a full local repository" "git clone $TEST_TMPDIR/full c"
allowed "unfiltered clone of a repository whose promisor is false" "git clone $TEST_TMPDIR/not-promisor c"
allowed "unfiltered clone of a directory that is not a repository" "git clone $TEST_TMPDIR c"
allowed "a remote subsection named with ' true' whose promisor is false" \
  "git clone $TEST_TMPDIR/promisor-subsection c"
allowed "fetch from the current repository, itself a partial clone" \
  'git fetch . main:topic' --cwd "$TEST_TMPDIR/partial"

expect_both "kill switch off: allowed" 0 --command 'git clone --filter=blob:none /srv/work/repo c' \
  -- CLAUDE_PLUGIN_OPTION_BLOCK_LOCAL_PARTIAL_CLONE_ENABLED=false

row=$(jq -r '.hooks.PreToolUse[] | select(.matcher == "Bash|PowerShell") | .hooks[] | ([.command // ""] + (.args // [])) | map(tostring) | join(" ")' "$HOOK_DIR/hooks.json")
assert_contains "hooks.json runs the guard on the Bash|PowerShell row" "$row" " block-local-partial-clone.sh"
assert_eq "plugin.json declares the kill switch, default on" "true" \
  "$(jq -r '.userConfig.block_local_partial_clone_enabled.default' "$HOOK_DIR/../.claude-plugin/plugin.json")"

report
