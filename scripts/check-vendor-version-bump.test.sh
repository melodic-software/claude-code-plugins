#!/usr/bin/env bash
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SELF_DIR/check-vendor-version-bump.sh"
. "$SELF_DIR/test-git-helpers.sh"

# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"
# shellcheck source=lib/fixture-tree.sh
. "$SELF_DIR/lib/fixture-tree.sh"

f=""

set_version() {
  local fixture="$1" name="$2" version="$3"
  printf '{"name":"%s","version":"%s"}\n' "$name" "$version" \
    >"$fixture/plugins/$name/.claude-plugin/plugin.json"
}

plugin() {
  local fixture="$1" name="$2"
  mkdir -p "$fixture/plugins/$name/.claude-plugin" "$fixture/plugins/$name/vendor/pkg"
  set_version "$@"
  printf 'module.exports = 1;\n' >"$fixture/plugins/$name/vendor/pkg/index.js"
}

commit_all() {
  git -C "$1" add -A
  git_test_config "$1" commit -qm "$2"
}

edit_vendor() { echo 'module.exports = 2;' >"$f/plugins/$1/vendor/pkg/index.js"; }

base_fixture() {
  local dir
  fixture_tree::build "$1" --sut "$SCRIPT" --git || return 1
  dir="${!1}"
  plugin "$dir" alpha 1.0.0
  plugin "$dir" beta 2.0.0
  commit_all "$dir" base
}

run_gate() (
  local fixture="$1"
  shift
  cd "$fixture" && bash scripts/check-vendor-version-bump.sh "$@"
)

expect_pass() {
  local out
  if out="$(run_gate "$f" --check-bump HEAD 2>&1)"; then
    ok "$1"
  else
    fail "$1: should pass, got: $out"
  fi
}

expect_stale() {
  local out status=0
  out="$(run_gate "$f" --check-bump HEAD 2>&1)" || status=$?
  if [[ "$status" -eq 1 && "$out" == *"STALE VERSION: a vendor/ tree of plugins/$2/"* ]]; then
    ok "$1"
  else
    fail "$1: should exit 1 with STALE VERSION for $2, got status $status: $out"
  fi
}

expect_exit_2_naming() {
  local out status=0
  out="$(run_gate "$f" --check-bump HEAD 2>&1)" || status=$?
  if [[ "$status" -eq 2 && "$out" == *"$2"* ]]; then
    ok "$1"
  else
    fail "$1: should exit 2 naming '$2', got status $status: $out"
  fi
}

write_shim() {
  mkdir -p "$f/shim"
  printf '#!/usr/bin/env bash\n%s\n' "$2" >"$f/shim/$1"
  chmod +x "$f/shim/$1"
}

failing_git_shim() {
  local sub="$1" real_git
  real_git="$(command -v git)"
  # shellcheck disable=SC2016  # the shim's ${1:-} and $@ are the SHIM's own expansions, deliberately unexpanded here
  write_shim git "$(printf 'if [ "${1:-}" = %s ]; then echo "fatal: simulated git %s failure" >&2; exit 128; fi\nexec %s "$@"' \
    "$sub" "$sub" "$real_git")"
}

base_fixture f
echo tweak >"$f/plugins/alpha/README.md"
expect_pass "passes when no vendor/ tree changed"
rm -rf "$f"

base_fixture f
edit_vendor alpha
set_version "$f" alpha 1.0.1
expect_pass "passes when the vendoring plugin bumped its version"
rm -rf "$f"

base_fixture f
edit_vendor alpha
expect_stale "vendor edit without a bump fails as STALE VERSION" alpha
rm -rf "$f"

base_fixture f
echo 'module.exports = 3;' >"$f/plugins/alpha/vendor/pkg/extra.js"
git -C "$f" add plugins/alpha/vendor/pkg/extra.js
if out="$(run_gate "$f" --check-bump HEAD 2>&1)"; then
  fail "added vendor file without a bump should fail, got success: $out"
else
  ok "an added vendor file without a bump fails"
fi
rm -rf "$f"

base_fixture f
git -C "$f" rm -q plugins/beta/vendor/pkg/index.js
expect_stale "a deleted vendor file without a bump fails" beta
rm -rf "$f"

base_fixture f
git -C "$f" mv plugins/alpha/vendor/pkg/index.js plugins/beta/vendor/pkg/moved.js
set_version "$f" beta 2.0.1
expect_stale "a cross-plugin vendor move without a source-plugin bump fails as STALE VERSION" alpha
rm -rf "$f"

base_fixture f
git -C "$f" mv plugins/alpha/vendor/pkg/index.js plugins/beta/vendor/pkg/moved.js
set_version "$f" alpha 1.0.1
set_version "$f" beta 2.0.1
expect_pass "a cross-plugin vendor move with both plugins bumped passes"
rm -rf "$f"

base_fixture f
edit_vendor alpha
set_version "$f" alpha 1.0.1
edit_vendor beta
if out="$(run_gate "$f" --check-bump HEAD 2>&1)"; then
  fail "one unbumped plugin of two should fail, got success: $out"
elif grep -q "tree of plugins/beta/ " <<<"$out" && ! grep -q "tree of plugins/alpha/ " <<<"$out"; then
  ok "names the unbumped plugin and not the bumped one"
else
  fail "expected beta named and alpha not, got: $out"
fi
rm -rf "$f"

add_fragment() {
  mkdir -p "$1/.changes/$2"
  printf -- '---\nbump: %s\n---\n\n### Fixed\n\n- x\n' "$3" >"$1/.changes/$2/feat-x-0123abcd.md"
  git -C "$1" add -A
}
base_fixture f
edit_vendor alpha
printf 'alpha\n' >"$f/scripts/fragment-plugins.txt"
add_fragment "$f" alpha patch
expect_pass "a fragment-mode plugin's vendor change passes with an added patch fragment"
rm -rf "$f"

base_fixture f
edit_vendor alpha
add_fragment "$f" alpha patch
if out="$(run_gate "$f" --check-bump HEAD 2>&1)"; then
  fail "a fragment must not stand in for a legacy plugin's bump, got success: $out"
elif grep -q "STALE VERSION: a vendor/ tree of plugins/alpha/ changed vs HEAD but plugins/alpha/.claude-plugin/plugin.json is still 1.0.0" <<<"$out" &&
  grep -q "^Bump the version of every plugin" <<<"$out" && ! grep -q "new-changelog-fragment.sh" <<<"$out"; then
  ok "a plugin not in fragment mode still needs the version bump, and is told so"
else
  fail "expected STALE VERSION and the bump message for legacy alpha, got: $out"
fi
rm -rf "$f"

base_fixture f
edit_vendor alpha
printf 'alpha\n' >"$f/scripts/fragment-plugins.txt"
if out="$(run_gate "$f" --check-bump HEAD 2>&1)"; then
  fail "a fragment-mode plugin with no fragment should fail, got success: $out"
elif grep -q "STALE VERSION: a vendor/ tree of plugins/alpha/ changed vs HEAD but alpha, in fragment mode, has no fragment for it" <<<"$out" &&
  grep -q "Run scripts/new-changelog-fragment.sh alpha patch" <<<"$out" &&
  grep -q "^Add a patch fragment for every plugin in fragment mode" <<<"$out" &&
  ! grep -q "^Bump the version" <<<"$out"; then
  ok "a fragment-mode plugin with no fragment is told to run new-changelog-fragment.sh"
else
  fail "expected the fragment command for alpha, got: $out"
fi
rm -rf "$f"

base_fixture f
printf 'alpha\n' >"$f/scripts/fragment-plugins.txt"
commit_all "$f" "fragment mode"
dependabot_base="$(git -C "$f" rev-parse HEAD)"
mkdir -p "$f/stub"
# shellcheck disable=SC2016  # the stub expands this when it runs
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$GH_ANSWER"\n' >"$f/stub/gh"
chmod +x "$f/stub/gh"
edit_vendor alpha
git -C "$f" add plugins
GIT_AUTHOR_NAME='dependabot[bot]' GIT_AUTHOR_EMAIL='49699333+dependabot[bot]@users.noreply.github.com' \
  GIT_COMMITTER_NAME=GitHub GIT_COMMITTER_EMAIL=noreply@github.com git_test_config "$f" commit -qm "build(deps): bump pkg"
run_dependabot_gate() {
  PATH="$f/stub:$PATH" GH_ANSWER="$1" CHANGELOG_PR_AUTHOR="$2" GITHUB_REPOSITORY=melodic-software/claude-code-plugins \
    run_gate "$f" --check-bump "$dependabot_base" 2>&1
}
if out="$(run_dependabot_gate true 'dependabot[bot]')" && grep -q "Dependabot-only change to a vendor/ tree of plugins/alpha/" <<<"$out"; then
  ok "a verified Dependabot vendor change to a fragment-mode plugin needs no fragment"
else
  fail "a verified Dependabot change set should pass, got: $out"
fi
if out="$(run_dependabot_gate false 'dependabot[bot]')"; then
  fail "an unverified Dependabot commit should not be exempt, got success: $out"
elif grep -q "STALE VERSION: a vendor/ tree of plugins/alpha/" <<<"$out"; then
  ok "an unverified Dependabot commit still needs a fragment"
else
  fail "expected STALE VERSION for an unverified commit, got: $out"
fi
if out="$(run_dependabot_gate true kyle-sexton)"; then
  fail "a pull request another author opened should not be exempt, got success: $out"
elif grep -q "STALE VERSION: a vendor/ tree of plugins/alpha/" <<<"$out"; then
  ok "a pull request another author opened still needs a fragment"
else
  fail "expected STALE VERSION for another author, got: $out"
fi
rm -rf "$f"

base_fixture f
plugin "$f" gamma 0.1.0
git -C "$f" add plugins/gamma
expect_pass "a plugin absent at the base ref is exempt (initial release carries the source)"
rm -rf "$f"

base_fixture f
git -C "$f" rm -rq plugins/beta
if out="$(run_gate "$f" --check-bump HEAD 2>&1)" && grep -q "plugins/beta/ is deleted" <<<"$out"; then
  ok "a plugin deleted on the branch is exempt (nothing left to version)"
else
  fail "deleted plugin's vendor tree should be exempt, got: $out"
fi
rm -rf "$f"

base_fixture f
edit_vendor alpha
git -C "$f" rm -q plugins/alpha/.claude-plugin/plugin.json
if out="$(run_gate "$f" --check-bump HEAD 2>&1)"; then
  fail "vendor edit with the manifest deleted should fail, got success: $out"
else
  ok "a deleted manifest cannot double as the gate's off switch"
fi
rm -rf "$f"

base_fixture f
mkdir -p "$f/plugins/alpha/skills/digest/vendor"
echo nested >"$f/plugins/alpha/skills/digest/vendor/lib.js"
git -C "$f" add plugins/alpha/skills/digest
expect_stale "an added skill-level vendor/ tree without a bump fails as STALE VERSION" alpha
rm -rf "$f"

base_fixture f
edit_vendor alpha
failing_git_shim diff
PATH="$f/shim:$PATH" expect_exit_2_naming "a failed git diff exits 2 instead of passing blind" "git diff failed"
rm -rf "$f"

base_fixture f
edit_vendor alpha
write_shim jq 'exit 127'
PATH="$f/shim:$PATH" expect_exit_2_naming "unusable jq exits 2 instead of exempting every plugin" "jq is required"
rm -rf "$f"

base_fixture f
printf '{"name":"alpha","version":\n' >"$f/plugins/alpha/.claude-plugin/plugin.json"
commit_all "$f" 'malformed manifest'
edit_vendor alpha
expect_exit_2_naming "a malformed base manifest exits 2 instead of exempting the plugin" "not valid JSON"
rm -rf "$f"

base_fixture f
printf '{"name":"alpha","version":\0"1.0.0"}\n' >"$f/plugins/alpha/.claude-plugin/plugin.json"
commit_all "$f" 'NUL-corrupted manifest'
printf '{"name":"alpha","version":"1.0.1"}\n' >"$f/plugins/alpha/.claude-plugin/plugin.json"
edit_vendor alpha
expect_exit_2_naming "a NUL-corrupted base manifest exits 2 instead of passing on a repaired version" "not valid JSON"
rm -rf "$f"

base_fixture f
printf '{"name":"alpha"}\n' >"$f/plugins/alpha/.claude-plugin/plugin.json"
commit_all "$f" 'version-less manifest'
edit_vendor alpha
expect_exit_2_naming "a version-less base manifest exits 2 instead of exempting the plugin" "has no version"
rm -rf "$f"

base_fixture f
edit_vendor alpha
failing_git_shim show
PATH="$f/shim:$PATH" expect_exit_2_naming "a failed git show exits 2 instead of exempting the plugin" "git show failed"
rm -rf "$f"

base_fixture f
edit_vendor alpha
write_shim sort 'echo "sort: simulated failure" >&2; exit 2'
PATH="$f/shim:$PATH" expect_exit_2_naming "a failed sort exits 2 instead of reporting nothing changed" "could not read"
rm -rf "$f"

base_fixture f
quoted_name='café.js'
printf 'module.exports = 9;\n' >"$f/plugins/alpha/vendor/pkg/$quoted_name"
git -C "$f" add "plugins/alpha/vendor/pkg/$quoted_name"
expect_stale "an added non-ASCII vendor path without a bump fails as STALE VERSION" alpha
rm -rf "$f"

base_fixture f
mkdir -p "$f/plugins/alpha/skills/lookup/vendor/pkg"
echo 'module.exports = 1;' >"$f/plugins/alpha/skills/lookup/vendor/pkg/index.js"
commit_all "$f" skill-vendor
echo 'module.exports = 2;' >"$f/plugins/alpha/skills/lookup/vendor/pkg/index.js"
expect_stale "a skill-level vendor edit without a bump fails as STALE VERSION" alpha
set_version "$f" alpha 1.0.1
expect_pass "a skill-level vendor edit with a bump passes"
rm -rf "$f"

base_fixture f
mkdir -p "$f/plugins/alpha/skills/lookup/scripts/vendor"
echo 'x' >"$f/plugins/alpha/skills/lookup/scripts/vendor/a.js"
git -C "$f" add -A
expect_pass "a vendor/ nested deeper than skills/<s>/ is not claimed by this gate"
rm -rf "$f"

base_fixture f
fork="$(git -C "$f" rev-parse HEAD)"
edit_vendor alpha
commit_all "$f" 'base moves on'
base_tip="$(git -C "$f" rev-parse HEAD)"
git -C "$f" checkout -q "$fork"
echo tweak >"$f/plugins/alpha/README.md"
if out="$(run_gate "$f" --check-bump "$base_tip" 2>&1)" && grep -q "No plugin vendor/ tree changed vs $base_tip" <<<"$out"; then
  ok "a branch behind its base is not judged on the base's later vendor edit"
else
  fail "a branch behind its base should pass on its own unvendored change, got: $out"
fi
edit_vendor beta
if out="$(run_gate "$f" --check-bump "$base_tip" 2>&1)"; then
  fail "a behind branch's own unbumped vendor edit should fail, got success: $out"
elif grep -q "STALE VERSION: a vendor/ tree of plugins/beta/ changed vs $base_tip" <<<"$out" && ! grep -q "plugins/alpha/" <<<"$out"; then
  ok "a behind branch's own unbumped vendor edit still fails, naming the ref as given"
else
  fail "expected STALE VERSION for beta only, vs $base_tip, got: $out"
fi
rm -rf "$f"

base_fixture f
base_tip="$(git -C "$f" rev-parse HEAD)"
git -C "$f" checkout -q --orphan unrelated
git_test_config "$f" commit -qm unrelated
edit_vendor alpha
status=0
out="$(run_gate "$f" --check-bump "$base_tip" 2>&1)" || status=$?
if [[ "$status" -eq 2 && "$out" == *"git merge-base"*"failed"* ]]; then
  ok "a base ref with no merge base with HEAD exits 2"
else
  fail "no merge base should exit 2 naming git merge-base, got status $status: $out"
fi
rm -rf "$f"

base_fixture f
expect_exit_2() {
  local label="$1"
  shift
  local status=0
  run_gate "$f" "$@" >/dev/null 2>&1 || status=$?
  if [[ "$status" -eq 2 ]]; then
    ok "$label exits 2"
  else
    fail "$label should exit 2, got $status"
  fi
}
expect_exit_2 "no arguments"
expect_exit_2 "missing base ref" --check-bump
expect_exit_2 "unresolvable base ref" --check-bump no-such-ref
rm -rf "$f"

test_harness::report
