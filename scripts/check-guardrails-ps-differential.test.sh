#!/usr/bin/env bash
# test-scope: plugins/guardrails/* scripts/assemble-plugins.sh scripts/plugin-bundles/* scripts/plugin-bundles.d/*.txt scripts/lib/plugin-bundle-manifests.sh
set -uo pipefail
export CLAUDE_CODE_SESSION_ATTENDED=0

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SELF_DIR/.." && pwd)"

# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"
# shellcheck source=lib/fixture-tree.sh
. "$SELF_DIR/lib/fixture-tree.sh"
# shellcheck source=lib/plugin-bundle-manifests.sh
. "$SELF_DIR/lib/plugin-bundle-manifests.sh"

f=""

CORPUS_LINES=(
  '"git reset --hard"'
  '"Write-Host {a}; git reset --hard"'
  '"pwsh -Command \"git reset --hard\""'
  '"git commit --no-verify -m x"'
  '"git status"'
  '"Write-Output ok"'
)

new_fixture() {
  fixture_tree::build "$1" --sut check-guardrails-ps-differential.sh --git --plugins --label ps-diff || return 1
  local root=${!1}
  local src_guardrails="$REPO_ROOT/plugins/guardrails"
  if [[ -f "$REPO_ROOT/scripts/ensure-assembled-plugins.sh" ]] &&
    bash "$REPO_ROOT/scripts/ensure-assembled-plugins.sh" --should-use 2>/dev/null; then
    bash "$REPO_ROOT/scripts/ensure-assembled-plugins.sh" --from-args plugins/guardrails/hooks/run-guards.sh >/dev/null || return 1
    src_guardrails="$REPO_ROOT/$(bash "$REPO_ROOT/scripts/ensure-assembled-plugins.sh" --print-root)/plugins/guardrails"
  fi
  cp -R "$src_guardrails" "$root/plugins/" || return 1
  {
    printf '# fixture corpus\n\n'
    printf '%s\n' "${CORPUS_LINES[@]}"
  } >"$root/corpus.jsonl"
  git_test_config "$root" add -A >/dev/null &&
    git_test_config "$root" commit -q -m base >/dev/null
}

prepend() {
  local file=$1 line=$2
  { head -n 1 "$file" && printf '%s\n' "$line" && tail -n +2 "$file"; } >"$file.new" && mv "$file.new" "$file"
}

LAST_OUT="" LAST_ERR="" LAST_RC=0
run_check() {
  local root=$1
  shift
  local -a envs=()
  while (($#)) && [[ "$1" != -- ]]; do
    envs+=("$1")
    shift
  done
  shift
  LAST_OUT=$(cd "$root" && env ${envs[@]+"${envs[@]}"} bash scripts/check-guardrails-ps-differential.sh "$@" 2>"$root/.err")
  LAST_RC=$?
  LAST_ERR=$(<"$root/.err")
}

expect() {
  local label=$1 want=$2 needle
  shift 2
  if ((LAST_RC != want)); then
    fail "$label (rc=$LAST_RC, want $want): stdout: $LAST_OUT stderr: $LAST_ERR"
    return
  fi
  for needle in "$@"; do
    if [[ "$LAST_OUT$LAST_ERR" != *"$needle"* ]]; then
      fail "$label: missing '$needle': stdout: $LAST_OUT stderr: $LAST_ERR"
      return
    fi
  done
  ok "$label"
}

refute() {
  if [[ "$LAST_OUT$LAST_ERR" == *"$2"* ]]; then
    fail "$1: unexpected '$2': stdout: $LAST_OUT stderr: $LAST_ERR"
  else
    ok "$1"
  fi
}

P=check-guardrails-ps-differential

new_fixture f || exit 1
run_check "$f" -- --corpus corpus.jsonl --jobs 4 HEAD
expect "identical trees: clean" 0 "6 commands against HEAD" "| block-dangerous-git, 31 token subsets |"
refute "identical trees: no regression line" "base exits 2, branch exits"

new_fixture f || exit 1
prepend "$f/plugins/guardrails/hooks/block-dangerous-git.sh" 'exit 0'
run_check "$f" CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ENABLED=false -- --corpus corpus.jsonl --jobs 4 HEAD
expect "consumer allows: fails" 1 "$P: block-dangerous-git: base exits 2, branch exits 0: git\\ reset\\ --hard" \
  "cell(s) where HEAD refuses"

new_fixture f || exit 1
cp -R "$f/plugins/guardrails" "$f/pristine"
printf '\nps::classify_git_command() { PS_SAFE_COMMAND=""; PS_SINK_TRIGGER=""; return 0; }\n' \
  >>"$f/plugins/guardrails/lib/powershell/ps-command.sh"
run_check "$f" CLAUDE_PLUGIN_ROOT="$f/pristine" -- --corpus corpus.jsonl --jobs 4 HEAD
expect "library allows: fails despite an inherited plugin root" 1 "base exits 2, branch exits 0: Write-Host\\ \\{a\\}\\;\\ git\\ reset\\ --hard"

new_fixture f || exit 1
jq '(.hooks.PreToolUse[] | select(.matcher == "Bash|PowerShell") | .hooks[]) |=
  if (.args | type) == "array" then
    .args |= map(select(. != "block-dangerous-git.sh"))
  else
    .command |= (split(" ") | map(select(. != "block-dangerous-git.sh")) | join(" "))
  end' \
  "$f/plugins/guardrails/hooks/hooks.json" >"$f/hooks.json.new" && mv "$f/hooks.json.new" "$f/plugins/guardrails/hooks/hooks.json"
run_check "$f" -- --corpus corpus.jsonl --jobs 4 HEAD
expect "row drops a guard: fails on the row" 1 "$P: row: base exits 2, branch exits 0: git\\ reset\\ --hard"
refute "row drops a guard: direct cells unchanged" "$P: block-dangerous-git: base exits 2"

new_fixture f || exit 1
prepend "$f/plugins/guardrails/hooks/block-dangerous-git.sh" \
  '[[ "${CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW-}" == *ps-unparsable-launcher* ]] && exit 0'
run_check "$f" -- --corpus corpus.jsonl --jobs 4 HEAD
expect "token-only allow: fails in the token cells" 1 \
  "$P: block-dangerous-git with ps-unparsable-launcher: base exits 2, branch exits 0: git\\ reset\\ --hard"
refute "token-only allow: token-free cells unchanged" "$P: block-dangerous-git: base exits 2"

new_fixture f || exit 1
prepend "$f/plugins/guardrails/hooks/block-no-verify.sh" 'exit 2'
run_check "$f" -- --corpus corpus.jsonl --jobs 4 HEAD
expect "branch-only refusal: reported, not failed" 0 "new refusal: block-no-verify: base exits 0, branch exits 2: git\\ status"

new_fixture f || exit 1
find "$f/plugins/guardrails/hooks" -name '*.test.sh' -delete
cat >"$f/plugins/guardrails/hooks/block-dangerous-git.test.sh" <<'EOF'
#!/usr/bin/env bash
here=$(dirname "$0")
printf '%s' '{"tool_name":"PowerShell","hook_event_name":"PreToolUse","tool_input":{"command":"git clean -fdx\nx"}}' | bash "$here/block-dangerous-git.sh"
printf '%s' '{"tool_name":"Bash","hook_event_name":"PreToolUse","tool_input":{"command":"git clean -fdx"}}' | bash "$here/block-dangerous-git.sh"
printf '%s' '{"tool_name":"PowerShell","hook_event_name":"PreToolUse","tool_input":{"command":"git status"}}' | bash "$here/block-no-verify.sh"
exit 0
EOF
git_test_config "$f" add -A >/dev/null && git_test_config "$f" commit -q -m stubs >/dev/null
run_check "$f" -- --harvest
expect "harvest: exits 0" 0
if [[ "$LAST_OUT" == $'"git clean -fdx\\nx"\n"git status"' ]]; then
  ok "harvest: PowerShell commands only, sorted, JSON-encoded"
else
  fail "harvest output: $LAST_OUT (stderr: $LAST_ERR)"
fi
if git -C "$f" diff --quiet; then
  ok "harvest: the working tree is left untouched"
else
  fail "harvest modified the working tree: $(git -C "$f" diff --stat)"
fi
sed -i 's/"\$__hu_input"$/"$__hu_input" /' "$f/plugins/guardrails/hooks/hook-stdin.sh" # portability-ok: fixture rewrite on the Linux CI runner
run_check "$f" -- --harvest
expect "harvest: a moved anchor is an environment error" 2 "anchor in hook-stdin.sh moved"

new_fixture f || exit 1
run_check "$f" -- --corpus corpus.jsonl
expect "no base ref: usage" 2 "usage:"
run_check "$f" -- --harvest HEAD
expect "--harvest with a ref: usage" 2 "usage:"
run_check "$f" -- --jobs 0 HEAD
expect "--jobs 0: usage" 2 "usage:"
run_check "$f" -- --bogus HEAD
expect "unknown option: usage" 2 "usage:"
run_check "$f" -- --corpus corpus.jsonl no-such-ref
expect "unresolvable ref" 2 "base ref not resolvable: no-such-ref"
run_check "$f" -- --corpus missing.jsonl HEAD
expect "missing corpus" 2 "corpus not found"
printf '{"not":"a string"}\n' >"$f/bad.jsonl"
run_check "$f" -- --corpus bad.jsonl HEAD
expect "non-string corpus line" 2 "not one JSON string per line"
printf '# only comments\n\n' >"$f/empty.jsonl"
run_check "$f" -- --corpus empty.jsonl HEAD
expect "empty corpus" 2 "corpus holds no command"

z=""
fixture_tree::build z --sut check-guardrails-ps-differential.sh --git --plugins --label ps-diff-zc || exit 1
cp -R "$REPO_ROOT/plugins/guardrails" "$z/plugins/" || exit 1
{
  plugin_bundle_manifests::cat "$REPO_ROOT" | grep -E '^[^#[:space:]]+[[:space:]]+plugins/guardrails/'
  [[ -f "$REPO_ROOT/scripts/shared-copies.txt" ]] && grep -E '^[^#[:space:]]+[[:space:]]+plugins/guardrails/' "$REPO_ROOT/scripts/shared-copies.txt"
} | awk '!seen[$0]++' >"$z/scripts/plugin-bundles.txt"
[[ -s "$z/scripts/plugin-bundles.txt" ]] || {
  echo "FAIL: zero-copy guardrails fixture manifest is empty" >&2
  exit 1
}
{
  [[ -f "$REPO_ROOT/scripts/plugin-bundle-parts.txt" ]] && cat "$REPO_ROOT/scripts/plugin-bundle-parts.txt"
  [[ -f "$REPO_ROOT/scripts/shared-copy-parts.txt" ]] && cat "$REPO_ROOT/scripts/shared-copy-parts.txt"
} | awk 'NR == FNR { c[$1] = 1; next } $1 in c && !seen[$0]++' "$z/scripts/plugin-bundles.txt" - >"$z/scripts/plugin-bundle-parts.txt"
cp "$REPO_ROOT/scripts/assemble-plugins.sh" "$REPO_ROOT/scripts/ensure-assembled-plugins.sh" "$z/scripts/" || exit 1
cp -R "$REPO_ROOT/scripts/plugin-bundles" "$z/scripts/" || exit 1
while read -r zsrc zdst _zrest; do
  [[ -n "$zsrc" && "$zsrc" != \#* ]] || continue
  rm -f "$z/$zdst"
  mkdir -p "$z/$(dirname "$zsrc")" && cp -p "$REPO_ROOT/$zsrc" "$z/$zsrc" || exit 1
  while read -r pcan ppart _prest; do
    [[ "$pcan" == "$zsrc" && -n "$ppart" ]] || continue
    rm -f "$z/$(dirname "$zdst")/$(basename "$ppart")"
    mkdir -p "$z/$(dirname "$ppart")" && cp -p "$REPO_ROOT/$ppart" "$z/$ppart" || exit 1
  done <"$z/scripts/plugin-bundle-parts.txt"
done <"$z/scripts/plugin-bundles.txt"
[[ ! -f "$z/plugins/guardrails/hooks/hook-stdin.sh" ]] || {
  echo "FAIL: zero-copy fixture still contains committed plugins/guardrails/hooks/hook-stdin.sh" >&2
  exit 1
}
printf '"git reset --hard"\n"git status"\n' >"$z/corpus.jsonl"
git_test_config "$z" add -A >/dev/null &&
  git_test_config "$z" commit -q -m zero-copy-base >/dev/null
run_check "$z" PLUGIN_TEST_ASSEMBLED_ROOT= -- --corpus corpus.jsonl HEAD
expect "zero-copy base commit assembles guardrails cleanly" 0 "refuses every PowerShell command HEAD refuses"

test_harness::report
