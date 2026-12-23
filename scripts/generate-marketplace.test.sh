#!/usr/bin/env bash
# test-scope: scripts/generate-marketplace.mjs .github/capabilities/plugin-release/marketplace-projector.ts .github/capabilities/package.json scripts/lib/marker-block.mjs scripts/lib/fixture-tree.sh scripts/lib/test-harness.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GENERATOR="$SELF_DIR/generate-marketplace.mjs"

# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"
# shellcheck source=lib/fixture-tree.sh
. "$SELF_DIR/lib/fixture-tree.sh"

tree=""

write_manifest() {
  mkdir -p "$1/plugins/$2/.claude-plugin"
  printf '%s\n' "$3" >"$1/plugins/$2/.claude-plugin/plugin.json"
}

mk_tree() {
  local dir
  fixture_tree::build "$1" || return 1
  dir="${!1}"
  mkdir -p "$dir/.claude-plugin"
  cat >"$dir/.claude-plugin/marketplace.json" <<'EOF'
{
  "name": "fixture",
  "plugins": [
    { "name": "beta", "source": "./plugins/beta", "category": "old", "tags": ["stale"], "defaultEnabled": false },
    { "name": "alpha", "source": "./plugins/alpha", "category": "old", "tags": ["stale"] }
  ]
}
EOF
  write_manifest "$dir" alpha '{ "name": "alpha", "keywords": ["a1", "a2"], "metadata": { "category": "testing" } }'
  write_manifest "$dir" beta '{ "name": "beta", "keywords": ["b1"], "metadata": { "category": "quality" } }'
}

run_gen() {
  local dir="$1"
  shift
  OUT="$(CHECK_DATA_ROOT="$dir" node "$GENERATOR" "$@" 2>&1)"
  CODE=$?
}

assert_fails() {
  local label="$1" dir="$2" expected="$3"
  run_gen "$dir"
  if [[ "$CODE" -ne 0 && "$OUT" == *"$expected"* ]]; then
    ok "$label"
  else
    fail "$label (exit=$CODE, output: $OUT)"
  fi
  rm -rf "$dir"
}

mk_tree tree
run_gen "$tree" --check
if [[ "$CODE" -ne 0 && "$OUT" == *"Marketplace drift"* && "$OUT" == *"First difference at generated line "* ]]; then
  ok "--check fails on stale entries and names the first differing line"
else
  fail "stale entries not detected (exit=$CODE: $OUT)"
fi

run_gen "$tree"
if [[ "$CODE" -eq 0 ]]; then ok "generate exits 0"; else fail "generate (exit=$CODE: $OUT)"; fi
run_gen "$tree" --check
if [[ "$CODE" -eq 0 ]]; then ok "--check exits 0 after generate"; else fail "--check after generate (exit=$CODE: $OUT)"; fi
expected='[{"name":"beta","source":"./plugins/beta","category":"quality","tags":["b1"],"defaultEnabled":false},{"name":"alpha","source":"./plugins/alpha","category":"testing","tags":["a1","a2"]}]'
actual="$(node -e 'console.log(JSON.stringify(JSON.parse(require("fs").readFileSync(process.argv[1], "utf8")).plugins))' "$tree/.claude-plugin/marketplace.json")"
if [[ "$actual" == "$expected" ]]; then
  ok "category and tags come from plugin.json; order and entry-owned fields stay"
else
  fail "entries: expected $expected, got $actual"
fi

write_manifest "$tree" alpha '{ "name": "alpha", "keywords": ["a1", "a3"], "metadata": { "category": "testing" } }'
run_gen "$tree" --check
if [[ "$CODE" -ne 0 && "$OUT" == *"generate-marketplace.mjs"* ]]; then
  ok "--check fails when plugin.json keywords change"
else
  fail "keyword drift not detected (exit=$CODE: $OUT)"
fi
rm -rf "$tree"

mk_tree tree
write_manifest "$tree" alpha '{ "name": "alpha", "keywords": ["a1"] }'
assert_fails "missing metadata.category names the plugin" "$tree" "alpha: plugin.json has no metadata.category"

mk_tree tree
write_manifest "$tree" alpha '{ "name": "alpha", "metadata": { "category": "testing" } }'
assert_fails "missing keywords names the plugin" "$tree" "alpha: plugin.json has no keywords"

mk_tree tree
write_manifest "$tree" alpha '{ "name": "gamma", "keywords": ["a1"], "metadata": { "category": "testing" } }'
assert_fails "plugin.json name must match the entry" "$tree" 'alpha: plugin.json at ./plugins/alpha names "gamma"'

DIST_SHA="0123456789abcdef0123456789abcdef01234567"
mk_tree tree
write_manifest "$tree" alpha '{ "name": "alpha", "description": "Alpha desc", "version": "1.2.3", "keywords": ["a1", "a2"], "metadata": { "category": "testing" } }'
write_manifest "$tree" beta '{ "name": "beta", "description": "Beta desc", "version": "2.0.0", "keywords": ["b1"], "metadata": { "category": "quality" } }'
run_gen "$tree" --mode git-subdir --dist-sha "$DIST_SHA"
if [[ "$CODE" -eq 0 ]] &&
  jq -e --arg sha "$DIST_SHA" '
    .plugins[0].name == "beta" and
    .plugins[0].source.source == "git-subdir" and
    .plugins[0].source.url == "https://github.com/melodic-software/claude-code-plugins.git" and
    .plugins[0].source.path == "plugins/beta" and
    .plugins[0].source.ref == "dist" and
    .plugins[0].source.sha == $sha and
    .plugins[0].defaultEnabled == false and
    .plugins[0].description == "Beta desc" and
    .plugins[0].version == "2.0.0" and
    .plugins[1].source.sha == $sha
  ' "$tree/.claude-plugin/marketplace.json" >/dev/null; then
  ok "--mode git-subdir --dist-sha projects canonical git-subdir entries and preserves defaultEnabled"
else
  fail "--mode git-subdir failed (exit=$CODE): $OUT"
fi

run_gen "$tree" --check
if [[ "$CODE" -eq 0 ]]; then
  ok "default --check preserves pinned git-subdir SHAs and metadata in sync"
else
  fail "default --check on git-subdir catalog failed (exit=$CODE): $OUT"
fi

run_gen "$tree" --mode git-subdir --dist-sha not-a-sha
if [[ "$CODE" -ne 0 && "$OUT" == *"40 lowercase hex"* ]]; then
  ok "invalid --dist-sha exits non-zero"
else
  fail "invalid --dist-sha should fail (exit=$CODE): $OUT"
fi
rm -rf "$tree"

test_harness::report
