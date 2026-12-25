#!/usr/bin/env bash
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SELF_DIR/.." && pwd)"
SCRIPT="$SELF_DIR/check-skill-portability.sh"

# shellcheck source=lib/fixture-tree.sh
. "$SELF_DIR/lib/fixture-tree.sh"

fx=""

REAL_TOKENS="$REPO_ROOT/scripts/skill-portability-tokens.txt"
. "$SELF_DIR/test-git-helpers.sh"

TEST_TOKENS="$(mktemp)"
printf '# token-class: branch\norigin/(main|master)\n' >"$TEST_TOKENS"
trap 'rm -f "$TEST_TOKENS"' EXIT

# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"

scan_with() {
  local tokens="$1"
  shift
  SKILL_PORTABILITY_TOKENS="$tokens" bash "$SCRIPT" --paths "$@"
}

scan_paths() {
  scan_with "$TEST_TOKENS" "$@"
}

tmpfile() {
  local f
  f="$(mktemp --suffix=.md)"
  printf '%s\n' "$1" >"$f"
  printf '%s' "$f"
}

tokenfile() {
  local f
  f="$(mktemp)"
  printf '%s\n' "$1" >"$f"
  printf '%s' "$f"
}

expect_clean() {
  local label="$1" tokens="$2" f out
  f="$(tmpfile "$3")"
  if out="$(scan_with "$tokens" "$f" 2>&1)"; then
    ok "$label"
  else
    fail "$label: expected no hit, got: $out"
  fi
  rm -f "$f"
}

expect_flagged_at() {
  local label="$1" tokens="$2" line="$4" clean_line="${5:-}" f out rc
  f="$(tmpfile "$3")"
  out="$(scan_with "$tokens" "$f" 2>&1)"
  rc=$?
  if [[ "$rc" -ne 1 || "$out" != *"COUPLING: ${f}:${line}:"* ]]; then
    fail "$label: expected exit 1 with line $line flagged, got exit $rc: $out"
  elif [[ -n "$clean_line" && "$out" == *":${clean_line}:"* ]]; then
    fail "$label: expected line $clean_line clean, got: $out"
  else
    ok "$label"
  fi
  rm -f "$f"
}

assert_staged() {
  local label="$1" pattern="$2"
  if grep -qxF -- "# $pattern" "$REAL_TOKENS"; then
    ok "staged $label pattern is present verbatim in the shipped token list"
  else
    fail "staged $label pattern not found verbatim in $REAL_TOKENS: $pattern"
  fi
}

assert_active() {
  local label="$1" pattern="$2"
  if grep -qxF -- "$pattern" "$REAL_TOKENS"; then
    ok "active $label pattern is present verbatim in the shipped token list"
  else
    fail "active $label pattern not found verbatim in $REAL_TOKENS: $pattern"
  fi
}

expect_flagged_at "bare origin/main fails with file:line" "$TEST_TOKENS" 'Base the diff on origin/main for the review.' 1

expect_flagged_at "bare origin/master fails" "$TEST_TOKENS" 'git checkout -b feature origin/master' 1

expect_clean "detection-first ladder passes (guarded)" "$TEST_TOKENS" 'git merge-base origin/HEAD HEAD (falling back to origin/main, then HEAD)'

expect_flagged_at "generic optional-dependency prose does not guard the active branch token" "$TEST_TOKENS" 'If using a rebase workflow, diff origin/main first.' 1

expect_flagged_at "standalone 'fallback' prose does not guard the active branch token" "$TEST_TOKENS" 'As a fallback for a network timeout, run git diff origin/main.' 1

BAD_TOKENS="$(mktemp)"
printf 'origin/(main\n' >"$BAD_TOKENS"
f="$(tmpfile 'diff against origin/main here')"
scan_with "$BAD_TOKENS" "$f" >/dev/null 2>&1
if [[ "$?" -eq 2 ]]; then
  ok "malformed active token exits 2 (fail closed, no silent pass)"
else
  fail "malformed active token should exit 2, not silently treat the file as clean"
fi
rm -f "$f" "$BAD_TOKENS"

EMPTY_TOKENS="$(mktemp)"
printf '# only comments\n#\n\n' >"$EMPTY_TOKENS"
f="$(tmpfile 'diff against origin/main here')"
scan_with "$EMPTY_TOKENS" "$f" >/dev/null 2>&1
rc=$?
scan_paths "$f" >/dev/null 2>&1
control=$?
if [[ "$rc" -eq 2 && "$control" -eq 1 ]]; then
  ok "a token list with no active patterns exits 2 (fail closed, gate never silently disabled)"
else
  fail "empty token list should exit 2 (got $rc); control with real tokens should be 1 (got $control)"
fi
rm -f "$f" "$EMPTY_TOKENS"

f="$(tmpfile 'nothing to flag here')"
scan_tmp="$(mktemp -d)" || exit 2
TMPDIR="$scan_tmp" scan_paths "$f" >/dev/null 2>&1
rc=$?
left="$(ls -A "$scan_tmp")"
if [[ "$rc" -eq 0 && -z "$left" ]]; then
  ok "a clean scan exits 0 and its EXIT trap removes the active-pattern temp file"
else
  fail "clean scan should exit 0 (got $rc) and leave TMPDIR empty (left: $left)"
fi
rm -rf "$scan_tmp" "$f"

expect_clean "same-line portability-ok passes" "$TEST_TOKENS" 'reset --hard origin/main <!-- portability-ok: fixture asserts the hardcode on purpose -->'

expect_flagged_at "empty portability-ok does not exempt" "$TEST_TOKENS" 'reset --hard origin/main <!-- portability-ok: -->' 1

expect_clean "comment-block-above portability-ok passes" "$TEST_TOKENS" '<!-- portability-ok: this reference is intentionally pinned -->
The base branch is origin/main here.'

expect_flagged_at "annotation covers line 2 only and does not leak past intervening code" "$TEST_TOKENS" '<!-- portability-ok: covers only the next line -->
diff against origin/main here
now a plain line
diff against origin/main again' 4 2

expect_flagged_at "content line with inline HTML comment does not extend pending_annot to the next line" "$TEST_TOKENS" '<!-- portability-ok: covers only line 2 -->
diff against origin/main here <!-- unrelated inline note, not an annotation -->
diff against origin/main again, unannotated' 3 2

for prefix in '- ' '> ' '* ' '+ ' '1. ' '2) ' '> - '; do
  expect_clean "container-nested annotation comment (\`${prefix}<!--\`) carries to the next line" "$TEST_TOKENS" "${prefix}<!-- portability-ok: container-nested annotation -->
The base branch is origin/main here."
done

expect_flagged_at "list-item content line with inline HTML comment does not extend pending_annot" "$TEST_TOKENS" '<!-- portability-ok: covers only line 2 -->
- diff against origin/main here <!-- inline note, not an annotation -->
- diff against origin/main again, unannotated' 3 2

expect_clean "blockquote-nested portability-scope declaration exempts the file" "$TEST_TOKENS" '> <!-- portability-scope: forge=github — inherent, declared boundary -->
This skill diffs origin/main and pushes with origin/master.'

expect_clean "whole-file portability-scope passes" "$TEST_TOKENS" '<!-- portability-scope: forge=github — inherent, declared boundary -->
This skill diffs origin/main and pushes with origin/master.'

expect_flagged_at "prose mentioning portability-scope: (not a genuine declaration) does not exempt the file" "$TEST_TOKENS" 'This gate supports a whole-file portability-scope: <reason> declaration.
Base the diff on origin/main for the review.' 2

expect_clean "a genuine #-comment portability-scope declaration also exempts the file" "$TEST_TOKENS" '# portability-scope: shell-script skill file, hash-comment style
Base the diff on origin/main for the review.'

fixture_tree::build fx --sut "$SCRIPT"
printf 'diff against origin/main\n' >"$fx/FOO=bar.md"
out="$(cd "$fx" && SKILL_PORTABILITY_TOKENS="$TEST_TOKENS" bash scripts/check-skill-portability.sh --paths "FOO=bar.md" 2>&1)"
rc=$?
if [[ "$rc" -ne 0 ]] && grep -q 'COUPLING: FOO=bar\.md:1:' <<<"$out"; then
  ok "a filename shaped like identifier=value is scanned, not silently dropped by awk"
else
  fail "an identifier=value-shaped filename must be scanned, not dropped (rc=$rc): $out"
fi
rm -rf "$fx"

fixture_tree::build fx --sut "$SCRIPT"
cp "$TEST_TOKENS" "$fx/t=custom.txt"
printf 'diff against origin/main\n' >"$fx/plain.md"
out="$(cd "$fx" && SKILL_PORTABILITY_TOKENS="t=custom.txt" bash scripts/check-skill-portability.sh --paths "plain.md" 2>&1)"
rc=$?
if [[ "$rc" -eq 1 ]] && grep -q 'COUPLING: plain\.md:1:' <<<"$out"; then
  ok "a token list shaped like identifier=value still loads its patterns"
else
  fail "an identifier=value-shaped token list must not silently disable the gate (rc=$rc): $out"
fi
cp "$TEST_TOKENS" "$fx/plain-tokens.txt"
out="$(cd "$fx" && SKILL_PORTABILITY_TOKENS="plain-tokens.txt" bash scripts/check-skill-portability.sh --paths "plain.md" 2>&1)"
if [[ "$?" -eq 1 ]] && grep -q 'COUPLING: plain\.md:1:' <<<"$out"; then
  ok "the same fixture flags through an ordinary token path (guard is discriminating)"
else
  fail "control case did not flag; the token-list assertion above is not discriminating"
fi
rm -rf "$fx"

expect_clean "staged tokens (raw.githubusercontent) remain inactive in the shipped list" "$REAL_TOKENS" 'This agnostic skill mentions raw.githubusercontent.com.'

f="$(tmpfile 'Build the project with dotnet build before continuing.')"
if out="$(scan_with "$REAL_TOKENS" "$f" 2>&1)"; then
  fail "activated ecosystem literal dotnet should fail in the shipped list, got success: $out"
elif grep -q "COUPLING: ${f}:1:" <<<"$out" && grep -q 'lib/references/ecosystem-resolution-overview.md' <<<"$out"; then
  ok "activated dotnet literal fails with file:line and names the ecosystem-resolution contract"
else
  fail "expected COUPLING on line 1 and ecosystem-resolution contract pointer, got: $out"
fi
rm -f "$f"

REMOTE_TOKEN='git([[:space:]]+-[^[:space:]]+([[:space:]]+[^[:space:]-][^[:space:]]*)?)*[[:space:]]+(push|fetch|pull|clone|ls-remote|remote (prune|show|add|rename|get-url|set-url))([[:space:]]+-[^[:space:]]+)*[[:space:]]+origin([^a-zA-Z0-9_/.-]|$)'
assert_staged 'remote-name' "$REMOTE_TOKEN"
rt="$(tokenfile "$REMOTE_TOKEN")"

expect_flagged_at "remote class: a bare origin remote argument fails with file:line" "$rt" 'Publish the branch with `git push origin HEAD` when the work is ready.' 1

expect_flagged_at "remote class: resolving the branch does not excuse a hardcoded remote name" "$rt" 'Fetch the base with `git fetch origin "$DEFAULT_BRANCH"` before merging.' 1

expect_flagged_at "remote class: a global option before the subcommand still flags the remote" "$rt" 'Re-fetch the base ref (`git -C <worktree> fetch origin <base>`) before merging.' 1

expect_flagged_at "remote class: a run of value-taking global options still flags the remote" "$rt" 'Run `git -c core.hooksPath=/dev/null --git-dir=/w/.git push origin HEAD` in the sandbox.' 1

expect_clean "remote class: global options on a non-remote subcommand are not false-positives" "$rt" 'Run `git -C "$WT" status`, then push to the origin remote you resolved.'

expect_clean "remote class: a resolved remote variable is not flagged" "$rt" 'REMOTE="$(bash scripts/resolve-remote.sh --push)"; git push "$REMOTE" HEAD
Re-fetch with `git -C "$WT" fetch "$REMOTE" "$BASE"` before merging.'

expect_clean "remote class: prose uses of the word origin are not flagged" "$rt" 'The lane requires cross-origin reads to succeed.
Each finding records its origin, and the origin of a default is what this gate tests.'

expect_flagged_at "remote class: a branch-detection ladder still flags on its hardcoded remote" "$rt" 'Resolve the default via `git ls-remote --symref origin HEAD`.' 1

expect_clean "remote class: a per-site portability-ok escape is honored" "$rt" 'Run `git fetch origin` here. <!-- portability-ok: this lane documents a single-remote reset -->'

rm -f "$rt"

GRAMMAR_TOKEN='`(feat|fix|refactor|chore|docs|test|build|perf|style)/`[^`]*`(feat|fix|refactor|chore|docs|test|build|perf|style)/`'
assert_staged 'branch-grammar' "$GRAMMAR_TOKEN"
gt="$(tokenfile "$GRAMMAR_TOKEN")"

expect_flagged_at "branch-grammar class: a shipped type enumeration fails with file:line" "$gt" 'Derive the type from the change: `feat/`, `fix/`, `refactor/`, `chore/`.' 1

expect_clean "branch-grammar class: deferring to the consumer's convention is not flagged" "$gt" "Read the branch convention from the project's CLAUDE.md or rules index; do not assume one."

expect_clean "branch-grammar class: ordinary prose paths are not false-positives" "$gt" 'Screenshots land under `build/shots/` and the contract under `docs/conventions/`.'

rm -f "$gt"

SHAPE_TOKEN='<type>/<'
assert_staged 'branch-shape' "$SHAPE_TOKEN"
st="$(tokenfile "$SHAPE_TOKEN")"

expect_flagged_at "branch-shape class: a shipped <type>/<slug> placeholder fails with file:line" "$st" 'Suggest `git checkout -b <type>/<topic-slug>` derived from the plan.' 1

expect_clean "branch-shape class: a convention-deferring suggestion is not flagged" "$st" "Propose a name following the project's own branch-naming convention."

rm -f "$st"

FORGE_TOKEN='raw\.githubusercontent\.com'
assert_staged 'forge-URL' "$FORGE_TOKEN"
ft="$(tokenfile "$FORGE_TOKEN")"

expect_flagged_at "forge class: a hardcoded raw content URL fails with file:line" "$ft" 'Apply the contract at <https://raw.githubusercontent.com/acme/plugins/main/docs/README.md> as written.' 1

expect_clean "forge class: a bundled CLAUDE_PLUGIN_ROOT reference is not flagged" "$ft" 'Read the bundled contract at `${CLAUDE_PLUGIN_ROOT}/reference/contract.md`.'

rm -f "$ft"

rt="$(tokenfile "$REMOTE_TOKEN")"

expect_clean "declared-scope: a portability-scope file is exempt from a Stage 2 class" "$rt" '<!-- portability-scope: forge=github — this skill wraps gh and is inherently GitHub-locked -->
Fetch with `git fetch origin` and publish with `git push origin HEAD`.'

expect_flagged_at "declared-scope: the otherwise identical undeclared file is still flagged" "$rt" 'Fetch with `git fetch origin` and publish with `git push origin HEAD`.' 1

expect_flagged_at "declared-scope: a per-site portability-ok covers its site only, not the file" "$rt" 'Run `git fetch origin` here. <!-- portability-ok: single-remote reset lane -->
Then review the result.
Finally run `git push origin HEAD` with no annotation at all.' 3 1

rm -f "$rt"

BOTH_TOKENS="$(mktemp)"
printf '# token-class: branch\n%s\n# token-class: remote\n%s\n' 'origin/(main|master)' "$REMOTE_TOKEN" >"$BOTH_TOKENS"

f="$(tmpfile 'Use `git merge-base origin/main HEAD` for the base, then `git fetch origin` to refresh.')"
out="$(scan_with "$BOTH_TOKENS" "$f" 2>&1)"
if grep -q 'origin/(main|master)' <<<"$out"; then
  fail "branch-detection evidence must still guard the BRANCH class on its own line: $out"
elif grep -q 'ls-remote' <<<"$out"; then
  ok "class-scoped guards: branch evidence guards the branch class but not the remote class"
else
  fail "expected the remote class flagged while the branch class stayed guarded, got: $out"
fi
rm -f "$f" "$BOTH_TOKENS"

f="$(tmpfile 'origin/main')"
scan_with "/nonexistent/tokens.txt" "$f" >/dev/null 2>&1
if [[ "$?" -eq 2 ]]; then
  ok "missing token list exits 2 (fail closed)"
else
  fail "missing token list should exit 2"
fi
rm -f "$f"

(cd "$REPO_ROOT" && SKILL_PORTABILITY_TOKENS="$TEST_TOKENS" bash "$SCRIPT" definitely-not-a-ref >/dev/null 2>&1)
if [[ "$?" -eq 2 ]]; then
  ok "invalid base ref exits 2 (fail closed)"
else
  fail "invalid base ref should exit 2"
fi

fixture_tree::build fx --sut "$SCRIPT"
mkdir -p \
  "$fx/plugins/alpha/skills/x/vendor" \
  "$fx/plugins/alpha/skills/x/evals" \
  "$fx/plugins/alpha/skills/x/scripts" \
  "$fx/plugins/alpha/agents" \
  "$fx/plugins/alpha/reference" \
  "$fx/plugins/alpha/context"
printf 'diff against origin/main\n' >"$fx/plugins/alpha/skills/x/SKILL.md"
printf 'origin/main\n' >"$fx/plugins/alpha/skills/x/vendor/upstream.md"
printf 'origin/main\n' >"$fx/plugins/alpha/skills/x/evals/e.md"
printf 'origin/main\n' >"$fx/plugins/alpha/skills/x/gen.test.sh"
printf 'Run dotnet build in this agent.\n' >"$fx/plugins/alpha/agents/reviewer.md"
printf 'Run dotnet build in this reference.\n' >"$fx/plugins/alpha/reference/guide.md"
printf 'Run dotnet build in this context.\n' >"$fx/plugins/alpha/context/notes.md"
printf 'dotnet build\n' >"$fx/plugins/alpha/skills/x/scripts/adapter.sh"
printf 'dotnet build\n' >"$fx/plugins/alpha/README.md"
out="$(cd "$fx" && SKILL_PORTABILITY_TOKENS="$REAL_TOKENS" bash scripts/check-skill-portability.sh --all 2>&1)"
rc=$?
if [[ "$rc" -ne 0 ]] &&
  grep -q 'skills/x/SKILL.md' <<<"$out" &&
  grep -q 'agents/reviewer.md' <<<"$out" &&
  grep -q 'reference/guide.md' <<<"$out" &&
  grep -q 'context/notes.md' <<<"$out" &&
  ! grep -qE '^COUPLING:.*(vendor/|evals/|test\.sh|scripts/adapter\.sh|README\.md)' <<<"$out"; then
  ok "--all scans skills, agents, reference, and context while excluding vendor/, evals/, *.test.sh, and executed-adapter .sh ecosystem hits"
else
  fail "--all widened scope or exclusions wrong (rc=$rc): $out"
fi
printf '<!-- portability-ok: R6 kept-adapter operation -->\nRun dotnet build in this agent.\n' >"$fx/plugins/alpha/agents/reviewer.md"
printf '<!-- portability-ok: R6 kept-adapter operation -->\nRun dotnet build in this reference.\n' >"$fx/plugins/alpha/reference/guide.md"
printf '<!-- portability-ok: R6 kept-adapter operation -->\nRun dotnet build in this context.\n' >"$fx/plugins/alpha/context/notes.md"
rm -f "$fx/plugins/alpha/skills/x/SKILL.md"
if (cd "$fx" && SKILL_PORTABILITY_TOKENS="$REAL_TOKENS" bash scripts/check-skill-portability.sh --all >/dev/null 2>&1); then
  ok "--all passes once agent, reference, and context hits are annotated"
else
  fail "--all should pass once agent, reference, and context hits are annotated"
fi
printf 'git diff origin/main\n' >"$fx/plugins/alpha/skills/x/scripts/adapter.sh"
if out="$(cd "$fx" && SKILL_PORTABILITY_TOKENS="$REAL_TOKENS" bash scripts/check-skill-portability.sh --all 2>&1)"; then
  fail "a .sh script with bare origin/main must still fail, got success: $out"
elif grep -q 'scripts/adapter.sh:1:' <<<"$out"; then
  ok "executed-adapter exemption is ecosystem-scoped: bare origin/main in .sh still fails"
else
  fail "expected scripts/adapter.sh:1 flagged for bare origin/main, got: $out"
fi
rm -rf "$fx"

fixture_tree::build fx --sut "$SCRIPT"
out="$(
  cd "$fx" &&
    git_init_test_repo "$fx" &&
    git -C "$fx" commit -q --allow-empty -m base &&
    base="$(git -C "$fx" rev-parse HEAD)" &&
    mkdir -p 'plugins/p/agents' 'plugins/p/reference' 'plugins/p/context' &&
    printf 'Use dotnet build here.\n' >'plugins/p/agents/a.md' &&
    printf 'Use dotnet build here.\n' >'plugins/p/reference/r.md' &&
    printf 'Use dotnet build here.\n' >'plugins/p/context/c.md' &&
    printf 'Use dotnet build here.\n' >'plugins/p/README.md' &&
    git -C "$fx" add -A >/dev/null 2>&1 &&
    git -C "$fx" commit -q -m add-widened &&
    SKILL_PORTABILITY_TOKENS="$REAL_TOKENS" bash scripts/check-skill-portability.sh "$base" 2>&1
)"
rc=$?
if [[ "$rc" -ne 0 ]] &&
  grep -q 'plugins/p/agents/a.md:1:' <<<"$out" &&
  grep -q 'plugins/p/reference/r.md:1:' <<<"$out" &&
  grep -q 'plugins/p/context/c.md:1:' <<<"$out" &&
  ! grep -q '^COUPLING:.*README\.md' <<<"$out"; then
  ok "diff-mode gates changed agent, reference, and context files and ignores plugin README.md"
else
  fail "diff-mode widened scope wrong (rc=$rc): $out"
fi
rm -rf "$fx"

fixture_tree::build fx --sut "$SCRIPT" --plugins
if (cd "$fx" && SKILL_PORTABILITY_TOKENS="$TEST_TOKENS" bash scripts/check-skill-portability.sh --all >/dev/null 2>&1); then
  ok "empty skill tree passes"
else
  fail "empty skill tree should pass"
fi
rm -rf "$fx"

fixture_tree::build fx --sut "$SCRIPT"
quoted_name="$(printf 'quoted-\303\251.md')"
out="$(
  cd "$fx" &&
    git_init_test_repo "$fx" &&
    git -C "$fx" commit -q --allow-empty -m base &&
    base="$(git -C "$fx" rev-parse HEAD)" &&
    mkdir -p 'plugins/p/skills/s' &&
    printf 'diff against origin/main\n' >'plugins/p/skills/s/plain.md' &&
    printf 'diff against origin/main\n' >"plugins/p/skills/s/${quoted_name}" &&
    git -C "$fx" add -A >/dev/null 2>&1 &&
    git -C "$fx" commit -q -m add-skills &&
    SKILL_PORTABILITY_TOKENS="$TEST_TOKENS" bash scripts/check-skill-portability.sh "$base" 2>&1
)"
rc=$?
if [[ "$rc" -ne 0 ]] &&
  grep -q 'plain.md:1:' <<<"$out" &&
  [[ "$(echo "$out" | grep -c 'COUPLING:')" -eq 2 ]]; then
  ok "diff-mode gates a Git-quoted (non-ASCII) changed path (not silently dropped)"
else
  fail "diff-mode should flag both the ASCII and non-ASCII coupling files (rc=$rc): $out"
fi
rm -rf "$fx"

et="$(tokenfile $'# token-class: ecosystem\n[Dd]otnet')"

expect_flagged_at "ecosystem class: a bare stack default fails with file:line" "$et" 'Build the project with `dotnet build` before running the tests.' 1

expect_clean "ecosystem class: a userConfig seam read on the line is honored" "$et" 'Run `${user_config.build_command}` — never assume dotnet build.'

expect_flagged_at "ecosystem class: prose about a seam does not stand in for a seam read" "$et" 'This skill has a userConfig seam, so run dotnet build here.' 1

expect_clean "ecosystem class: a placeholder with an explicit illustration lead is honored" "$et" 'Run `<build-command>` — e.g. `dotnet build`, `npm run build`, `cargo build`.'

expect_clean "ecosystem class: 'for example' is accepted as an illustration lead" "$et" 'Run `<build-command>` — for example `dotnet build` or `npm run build`.'

expect_clean "ecosystem class: 'such as' is accepted as an illustration lead" "$et" 'Run `<build-command>`, such as `dotnet build` or `cargo build`.'

expect_flagged_at "ecosystem class: a placeholder without an illustration lead still flags" "$et" 'Run dotnet build from <repo-root> before continuing.' 1

expect_flagged_at "ecosystem class: an illustration lead without a placeholder still flags" "$et" 'Build the project, e.g. run dotnet build at the repository root.' 1

expect_clean "ecosystem class: a per-site portability-ok escape is honored" "$et" 'Run `dotnet build`. <!-- portability-ok: this plugin ships a .NET analyzer -->'

expect_clean "ecosystem class: a whole-file portability-scope declaration is honored" "$et" '<!-- portability-scope: this skill targets .NET solutions only -->
Run `dotnet build` to restore and compile.'

expect_flagged_at "ecosystem class: branch-detection evidence does not excuse a stack default" "$et" 'Resolve the base with `git symbolic-ref refs/remotes/origin/HEAD`, then run dotnet build.' 1

expect_flagged_at "branch class: an ecosystem seam read does not excuse a branch default" "$TEST_TOKENS" 'Read `${user_config.build_command}`, then diff against origin/main.' 1

rm -f "$et"

ACTIVE_ECOSYSTEM_COVERAGE=(
  '[Dd]otnet' 'dotnet build'
  '(^|[^a-zA-Z0-9_])\.NET([^a-zA-Z0-9_]|$)' 'the .NET SDK'
  '\.csproj' 'src/App.csproj'
  '(^|[^a-zA-Z0-9_])C#([^a-zA-Z0-9_]|$)' 'the C# compiler'
  '[Bb]lazor' 'Blazor components'
  '\.sln([^a-zA-Z0-9_]|$)' 'App.sln here'
  '\.razor' 'Page.razor here'
  '\*\*/\*\.cs([^a-zA-Z0-9_]|$)' 'the **/*.cs glob'
  '(^|[^a-zA-Z0-9_])fast-check([^a-zA-Z0-9_]|$)' 'the fast-check runner'
  '(^|[^a-zA-Z0-9_])proptest([^a-zA-Z0-9_]|$)' 'the proptest crate'
  '(^|[^a-zA-Z0-9_])jqwik([^a-zA-Z0-9_]|$)' 'the jqwik engine'
  '(^|[^a-zA-Z0-9_])Chakra([^a-zA-Z0-9_]|$)' 'the Chakra UI library'
  '(^|[^a-zA-Z0-9_])Vue([^a-zA-Z0-9_]|$)' 'the Vue framework'
  '(^|[^a-zA-Z0-9_])Svelte([^a-zA-Z0-9_]|$)' 'the Svelte framework'
  '(^|[^a-zA-Z0-9_])FluentAssertions([^a-zA-Z0-9_]|$)' 'FluentAssertions here'
  '(^|[^a-zA-Z0-9_])AutoFixture([^a-zA-Z0-9_]|$)' 'AutoFixture here'
  '(^|[^a-zA-Z0-9_])Moq([^a-zA-Z0-9_]|$)' 'Moq here'
  '(^|[^a-zA-Z0-9_])NSubstitute([^a-zA-Z0-9_]|$)' 'NSubstitute here'
  '(^|[^a-zA-Z0-9_])RSpec([^a-zA-Z0-9_]|$)' 'RSpec here'
  '(^|[^a-zA-Z0-9_])Dapper([^a-zA-Z0-9_]|$)' 'Dapper here'
)
for ((i = 0; i < ${#ACTIVE_ECOSYSTEM_COVERAGE[@]}; i += 2)); do
  pat="${ACTIVE_ECOSYSTEM_COVERAGE[i]}"
  sample="${ACTIVE_ECOSYSTEM_COVERAGE[i + 1]}"
  tf="$(tokenfile "$pat")"
  control="$(tmpfile "Then run ${sample} at the repository root.")"
  guarded="$(tmpfile "Read \`\${user_config.build_command}\` — never assume ${sample}.")"
  if scan_with "$tf" "$control" >/dev/null 2>&1; then
    fail "coverage fixture for '$pat' does not match it — the assertion would be vacuous"
  elif scan_with "$REAL_TOKENS" "$guarded" >/dev/null 2>&1; then
    ok "ecosystem class membership: '$pat' is in the shipped ecosystem class"
  else
    fail "active ecosystem literal '$pat' is outside the shipped ecosystem class"
  fi
  rm -f "$tf" "$control" "$guarded"
done

expect_flagged_at "Clean-Architecture vocabulary is ACTIVE in the shipped token list" "$REAL_TOKENS" 'Place the handler in the Application layer per Clean Architecture.' 1

expect_clean "Clean-Architecture vocabulary is excused by a declared narrower scope" "$REAL_TOKENS" '<!-- portability-scope: this skill teaches Clean Architecture itself -->
Place the handler in the Application layer per Clean Architecture.'

expect_clean "Clean-Architecture vocabulary is excused by placeholder-plus-illustration" "$REAL_TOKENS" 'Organize by `<architecture-style>` — e.g. Clean Architecture, vertical slices.'

expect_flagged_at "architecture token: an unrelated userConfig read does not excuse it" "$REAL_TOKENS" 'Read `${user_config.test_command}`, then place handlers per Clean Architecture.' 1

expect_clean "architecture token: 'Clean Archive' is not a Clean-Architecture hit" "$REAL_TOKENS" 'Move the tarball to the Clean Archive directory before pruning.'

expect_clean "architecture token: a match cannot begin inside a preceding word" "$REAL_TOKENS" 'The reviewer called the result UnClean Architecture, half-migrated.'

for ((i = 0; i < ${#ACTIVE_ECOSYSTEM_COVERAGE[@]}; i += 2)); do
  assert_active 'ecosystem literal' "${ACTIVE_ECOSYSTEM_COVERAGE[i]}"
done

if grep -q '[\]b' < <(grep -vE '^[[:space:]]*(#|$)' "$REAL_TOKENS"); then
  fail "a backslash-b word-boundary escape reached an ACTIVE token — POSIX ERE does not define it"
else
  ok "no ACTIVE token carries a backslash-b word-boundary escape"
fi

expect_clean "ecosystem-only portability-scope excuses ecosystem tokens" "$REAL_TOKENS" '<!-- portability-scope: ecosystem=dotnet - declared C# surface -->
Inspect src/App.csproj with dotnet build and C# rules.'

f="$(tmpfile '<!-- portability-scope: ecosystem=dotnet - declared C# surface -->
Base the diff on origin/main and inspect App.csproj.')"
if out="$(scan_with "$REAL_TOKENS" "$f" 2>&1)"; then
  fail "ecosystem-only portability-scope must not waive origin/main: $out"
elif grep -q "COUPLING: ${f}:2: origin/(main|master) ->" <<<"$out" && ! grep -q '\\.csproj ->' <<<"$out"; then
  ok "ecosystem-only portability-scope still enforces origin/main"
else
  fail "expected line 2 origin/main flagged without csproj, got: $out"
fi
rm -f "$f"

f="$(tmpfile '<!-- portability-scope: ecosystem=dotnet - declared C# surface -->
Place handlers per Clean Architecture in App.csproj.')"
if out="$(scan_with "$REAL_TOKENS" "$f" 2>&1)"; then
  fail "ecosystem-only portability-scope must not waive Clean Architecture: $out"
elif grep -q "COUPLING: ${f}:2: .*Clean Arch" <<<"$out" && ! grep -q '\\.csproj ->' <<<"$out"; then
  ok "ecosystem-only portability-scope still enforces Clean Architecture"
else
  fail "expected line 2 Clean Architecture flagged without csproj, got: $out"
fi
rm -f "$f"

test_harness::report
