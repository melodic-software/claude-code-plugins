#!/usr/bin/env bash
# test-scope: scripts/check-affected.sh scripts/lib/comment-lint-merge-base.sh scripts/check-affected-gates.txt plugins/code-tidying/git-hooks/* plugins/code-tidying/lib/* plugins/code-tidying/scripts/*
set -uo pipefail
unset STANDARDS_DIR

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh" || exit 2
# shellcheck source=test-git-helpers.sh
. "$SELF_DIR/test-git-helpers.sh" || exit 2
# shellcheck source=lib/check-affected-harness.sh
. "$SELF_DIR/lib/check-affected-harness.sh" || exit 2

if ! python3 -c 'import pygments' 2>/dev/null; then
  echo "FAIL - python3 cannot import pygments, which the comment lint needs" >&2
  exit 1
fi

tmp="$(mktemp -d)" || exit 2
trap 'rm -rf "$tmp"' EXIT
repo="$tmp/repo"
planted="$tmp/planted.sh"
printf '#!/bin/sh\necho "$1"\n# set the cache up\n' >"$planted"
chmod +x "$planted"
mkdir -p "$repo/scripts/lib"
git_init_test_repo "$repo" || exit 2
cp "$SELF_DIR/check-affected.sh" "$SELF_DIR/check-affected-gates.txt" "$repo/scripts/"
cp "$SELF_DIR/lib/run-checks-excludes.sh" "$repo/scripts/lib/"
printf '#!/bin/sh\necho "$1"\n' >"$repo/tool.sh"
commit_all "$repo" base
git_test_config "$repo" branch -q bare
printf 'x\n' >"$repo/notes.txt"
git_test_config "$repo" add notes.txt
git_test_config "$repo" commit -q -m notes

check_affected_args=(--no-fetch)

run -- --base bare
check "a tree without the comment-lint hook skips comment-lint" \
  '[[ $ERR == *"SKIP comment-lint (no plugins/code-tidying/git-hooks/comment-lint.sh beside this script)"* ]]'

mkdir -p "$repo/plugins/code-tidying" "$repo/docs/conventions"
cp "$SELF_DIR/lib/comment-lint-merge-base.sh" "$repo/scripts/lib/"
code_tidying_src="$SELF_DIR/../plugins/code-tidying"
if [[ -f "$SELF_DIR/ensure-assembled-plugins.sh" ]] &&
  bash "$SELF_DIR/ensure-assembled-plugins.sh" --should-use 2>/dev/null; then
  resolved_lint="$(bash "$SELF_DIR/ensure-assembled-plugins.sh" --resolve plugins/code-tidying/git-hooks/comment-lint.sh)" || exit 2
  code_tidying_src="${resolved_lint%/git-hooks/comment-lint.sh}"
fi
for part in git-hooks lib scripts; do
  cp -R "$code_tidying_src/$part" "$repo/plugins/code-tidying/"
done
printf 'comment_posture: necessary\ncomment_lint: block\n' >"$repo/docs/conventions/comment-policy.yaml"
commit_all "$repo" lint-base
git_test_config "$repo" branch -q lint-base
printf '#!/bin/sh\necho "$1" "$2"\n' >"$repo/tool.sh"
git_test_config "$repo" commit -q -am clean-tool

mkdir -p "$tmp/nopy"
printf '#!/bin/sh\nexit 1\n' >"$tmp/nopy/python3"
chmod +x "$tmp/nopy/python3"
run PATH="$tmp/nopy:$PATH" -- --base lint-base
check "a python3 that cannot import pygments skips comment-lint, not a failure" \
  '[[ $ERR == *"SKIP comment-lint (python3 with pygments not installed)"* && $ERR != *"FAIL comment-lint"* ]]'

run -- --base lint-base
check "a change with no comment passes comment-lint" \
  '[[ $ERR != *"FAIL comment-lint"* && $ERR != *"SKIP comment-lint"* && $ERR != *"CI only: comment-lint "* ]]'

cp "$planted" "$repo/tool.sh"
git_test_config "$repo" commit -q -am planted-tool
run -- --base lint-base
check "a committed comment the posture disallows fails comment-lint at its line" \
  '[[ $RC == 1 && $ERR == *"FAIL comment-lint"* && $ERR == *"tool.sh:3:"* ]]'

printf 'comment_posture: necessary\ncomment_lint: off\n' >"$repo/docs/conventions/comment-policy.yaml"
git_test_config "$repo" commit -q -am lint-off
run -- --base lint-base
check "the merge-base's comment_lint level decides, not one the branch sets" \
  '[[ $RC == 1 && $ERR == *"FAIL comment-lint"* && $ERR == *"tool.sh:3:"* ]]'

git_test_config "$repo" reset -q --hard lint-base
printf '{"schemaVersion":1,"conventions":{"commentPolicy":{"lint":"block"}}}\n' >"$repo/automation.json"
printf 'comment_posture: necessary\ncomment_lint: off\n' >"$repo/docs/conventions/comment-policy.yaml"
git_test_config "$repo" add -A
git_test_config "$repo" commit -q -m automation-base
git_test_config "$repo" branch -q automation-base
cp "$planted" "$repo/tool.sh"
printf '{"schemaVersion":1}\n' >"$repo/automation.json"
git_test_config "$repo" commit -q -am planted-tool-automation-off
run -- --base automation-base
check "the merge-base's automation.json sets the level, not the one the branch edits" \
  '[[ $RC == 1 && $ERR == *"FAIL comment-lint"* && $ERR == *"tool.sh:3:"* ]]'

git_test_config "$repo" reset -q --hard automation-base
printf '{"schemaVersion":1,"conventions":{"commentPolicy":{"lint":""}}}\n' >"$repo/automation.json"
git_test_config "$repo" commit -q -am broken-automation-base
git_test_config "$repo" branch -q broken-automation-base
cp "$planted" "$repo/tool.sh"
git_test_config "$repo" commit -q -am planted-tool-automation-unrepaired
run -- --base broken-automation-base
check "an unreadable setting in the merge-base's automation.json is a skip that names it and its fix, not a pass" \
  '[[ $ERR == *"SKIP comment-lint: automation.json: conventions.commentPolicy.lint is not one non-empty line"*"Fix: "*"Not a fix: "* && $ERR == *"SKIP comment-lint (could not run, exit 2"* ]]'
printf '{"schemaVersion":1,"conventions":{"commentPolicy":{"lint":"block"}}}\n' >"$repo/automation.json"
git_test_config "$repo" commit -q -am repaired-automation
run -- --base broken-automation-base
check "the change's repair of that setting takes effect" \
  '[[ $RC == 1 && $ERR == *"FAIL comment-lint"* && $ERR == *"tool.sh:3:"* && $ERR != *"SKIP comment-lint"* ]]'
git_test_config "$repo" rm -q automation.json
git_test_config "$repo" commit -q -m deleted-automation
run -- --base broken-automation-base
check "deleting the unreadable automation.json is no repair" \
  '[[ $ERR == *"SKIP comment-lint: automation.json: conventions.commentPolicy.lint is not one non-empty line"* && $ERR == *"SKIP comment-lint (could not run, exit 2"* ]]'

git_test_config "$repo" reset -q --hard lint-base
printf 'comment_posture: necessary\ncomment_lint: blocked\n' >"$repo/docs/conventions/comment-policy.yaml"
cp "$planted" "$repo/tool.sh"
git_test_config "$repo" commit -q -am unknown-level
run -- --base lint-base
check "a change that sets an unknown comment_lint level is a skip that names the file and the fix, not a pass" \
  '[[ $ERR == *"SKIP comment-lint: docs/conventions/comment-policy.yaml: comment_lint is '\''blocked'\''"*"Fix: "*"Not a fix: "* && $ERR == *"SKIP comment-lint (could not run, exit 2"* ]]'
git_test_config "$repo" branch -q unknown-level-base
printf '# drop the cache\n' >>"$repo/tool.sh"
git_test_config "$repo" commit -q -am planted-over-unknown-level
run -- --base unknown-level-base
check "an unknown comment_lint level in the merge-base is the same skip" \
  '[[ $ERR == *"SKIP comment-lint: docs/conventions/comment-policy.yaml: comment_lint is '\''blocked'\''"* && $ERR == *"SKIP comment-lint (could not run, exit 2"* ]]'
printf 'comment_posture: necessary\ncomment_lint: block\n' >"$repo/docs/conventions/comment-policy.yaml"
git_test_config "$repo" commit -q -am repaired-level
run -- --base unknown-level-base
check "the change's repair of that level takes effect" \
  '[[ $RC == 1 && $ERR == *"FAIL comment-lint"* && $ERR == *"tool.sh:4:"* && $ERR != *"SKIP comment-lint"* ]]'

git_test_config "$repo" reset -q --hard lint-base
cp "$planted" "$repo/tool.sh"
run -- --uncommitted
check "an uncommitted comment the posture disallows fails comment-lint under --uncommitted" \
  '[[ $RC == 1 && $ERR == *"FAIL comment-lint"* && $ERR == *"tool.sh:3:"* ]]'

git_test_config "$repo" reset -q --hard lint-base
mkdir -p "$repo/team-conventions"
git_test_config "$repo" mv docs/conventions/comment-policy.yaml team-conventions/comment-policy.yaml
printf '<!-- BEGIN GENERATED: convention-home -->\nTeam conventions live in `team-conventions`.\n<!-- END GENERATED: convention-home -->\n' >"$repo/AGENTS.md"
git_test_config "$repo" add AGENTS.md
git_test_config "$repo" commit -q -m home-base
git_test_config "$repo" branch -q home-base
cp "$planted" "$repo/tool.sh"
git_test_config "$repo" commit -q -am planted-tool-home
run -- --base home-base
check "a merge-base whose AGENTS.md points at a non-default home reads its comment_lint level there" \
  '[[ $RC == 1 && $ERR == *"FAIL comment-lint"* && $ERR == *"tool.sh:3:"* ]]'

git_test_config "$repo" reset -q --hard lint-base
git_test_config "$repo" mv docs/conventions/comment-policy.yaml docs/conventions/comment-policy.org.yaml
git_test_config "$repo" commit -q -m org-base
git_test_config "$repo" branch -q org-base
cp "$planted" "$repo/tool.sh"
printf 'comment_lint: off\n' >"$repo/docs/conventions/comment-policy.org.yaml"
git_test_config "$repo" commit -q -am planted-tool-org-off
run -- --base org-base
check "the merge-base's org file sets the level, not the org file the branch edits" \
  '[[ $RC == 1 && $ERR == *"FAIL comment-lint"* && $ERR == *"tool.sh:3:"* ]]'

git_test_config "$repo" reset -q --hard lint-base
git_test_config "$repo" rm -q docs/conventions/comment-policy.yaml
mkdir -p "$repo/lib" "$repo/docs/conventions"
cat >"$repo/lib/org-standards.sh" <<'SH'
#!/usr/bin/env bash
[[ -n "${FAKE_STANDARDS:-}" ]] && grep -qx 'standards_repository: melodic-software/standards' "$3/docs/conventions/source-control.yaml" &&
  printf '%s\n' "$FAKE_STANDARDS"
SH
printf 'standards_repository: melodic-software/standards\n' >"$repo/docs/conventions/source-control.yaml"
commit_all "$repo" std-base
git_test_config "$repo" branch -q std-base
cp "$planted" "$repo/tool.sh"
printf 'x: 1\n' >"$repo/docs/conventions/source-control.yaml"
git_test_config "$repo" commit -q -am planted-tool-std
make_standards_checkout() {
  mkdir -p "$1/components/comment-policy"
  printf 'comment_posture: necessary\ncomment_lint: block\n' >"$1/components/comment-policy/comment-policy.org.yaml"
  git init -q "$1"
  git -C "$1" config remote.origin.url https://github.com/melodic-software/standards
  git -C "$1" add components
}
make_standards_checkout "$tmp/rules"
run FAKE_STANDARDS="$tmp/rules" -- --base std-base
check "a merge-base that names a standards repository reads its comment_lint level there" \
  '[[ $RC == 1 && $ERR == *"FAIL comment-lint"* && $ERR == *"tool.sh:3:"* ]]'
run -- --base std-base
check "a standards repository that cannot be read is a named skip, not a pass" \
  '[[ $ERR == *"SKIP comment-lint: "*"melodic-software/standards"*"did not run"* && $ERR != *"FAIL comment-lint"* ]]'
make_standards_checkout "$repo/.git/info/lefthook-remotes/standards-main"
run -- --base std-base
check "the checkout lefthook keeps in the clone serves when the org layer cannot be read" \
  '[[ $RC == 1 && $ERR == *"FAIL comment-lint"* && $ERR == *"tool.sh:3:"* ]]'

git_test_config "$repo" reset -q --hard std-base
printf 'comment_lint: report\n' >"$repo/docs/conventions/comment-policy.org.yaml"
git_test_config "$repo" add -A
git_test_config "$repo" commit -q -m std-org-base
git_test_config "$repo" branch -q std-org-base
cp "$planted" "$repo/tool.sh"
git_test_config "$repo" commit -q -am planted-tool-std-org
run -- --base std-org-base
check "the named standards repository sets the level over a weaker org file in the repository" \
  '[[ $RC == 1 && $ERR == *"FAIL comment-lint"* && $ERR == *"tool.sh:3:"* ]]'

test_harness::report
