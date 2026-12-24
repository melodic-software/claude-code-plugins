#!/usr/bin/env bash
# test-scope: scripts/assemble-plugins.sh scripts/test-git-helpers.sh scripts/plugin-bundles/package.json scripts/plugin-bundles/cli.ts scripts/plugin-bundles/adapters.ts scripts/plugin-bundles/assembler.ts scripts/plugin-bundles/bundle-manifest.ts scripts/plugin-bundles/ports.ts
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
SUT="$REPO_ROOT/scripts/assemble-plugins.sh"

# shellcheck source=lib/test-harness.sh
. "$SCRIPT_DIR/lib/test-harness.sh"
# shellcheck source=test-git-helpers.sh
. "$SCRIPT_DIR/test-git-helpers.sh"

TMP="$(mktemp -d)" || exit 2
EXTERNAL_TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP" "$EXTERNAL_TMP"' EXIT

mkdir -p "$TMP/lib" "$TMP/scripts" "$TMP/plugins/alpha/.claude-plugin" "$TMP/plugins/alpha/hooks" "$TMP/plugins/beta/.claude-plugin"

printf '#!/usr/bin/env bash\necho canonical-helper\n' >"$TMP/lib/helper.sh"
chmod +x "$TMP/lib/helper.sh"
printf 'export const version = 1;\n' >"$TMP/lib/util.mjs"

printf '{"name": "alpha", "version": "1.0.0", "description": "alpha plugin"}\n' >"$TMP/plugins/alpha/.claude-plugin/plugin.json"
printf '#!/usr/bin/env bash\necho alpha-hook\n' >"$TMP/plugins/alpha/hooks/run.sh"
chmod +x "$TMP/plugins/alpha/hooks/run.sh"
printf '{"name": "beta", "version": "2.0.0", "description": "beta plugin"}\n' >"$TMP/plugins/beta/.claude-plugin/plugin.json"

cat >"$TMP/scripts/plugin-bundles.txt" <<'EOF'
# Fixture bundle manifest
lib/helper.sh plugins/alpha/scripts/helper.sh
lib/util.mjs plugins/alpha/lib/util.mjs
lib/util.mjs plugins/beta/lib/util.mjs
EOF

out="$(bash "$SUT" --root "$TMP" --check 2>&1)"
rc=$?
if [[ $rc -eq 0 ]] && grep -q '3 entries verified' <<<"$out"; then
  ok "--check passes for valid fixture manifest"
else
  fail "--check should pass (rc=$rc): $out"
fi

out="$(bash "$SUT" --root "$TMP" --print-manifest 2>&1)"
rc=$?
expected_manifest=$'src\tlib/helper.sh\ncopy\tplugins/alpha/scripts/helper.sh\nsrc\tlib/util.mjs\ncopy\tplugins/alpha/lib/util.mjs\ncopy\tplugins/beta/lib/util.mjs'
if [[ $rc -eq 0 && "$out" == "$expected_manifest" ]]; then
  ok "--print-manifest emits affected-tests-compatible TSV"
else
  fail "--print-manifest mismatch (rc=$rc): $out"
fi

out="$(bash "$SUT" --root "$TMP" --plugin alpha 2>&1)"
rc=$?
if [[ $rc -eq 0 && -f "$TMP/.dist/plugins/alpha/scripts/helper.sh" && -x "$TMP/.dist/plugins/alpha/scripts/helper.sh" && -x "$TMP/.dist/plugins/alpha/hooks/run.sh" && ! -d "$TMP/.dist/plugins/beta" ]]; then
  ok "--plugin alpha assembles only alpha and preserves executable bits"
else
  fail "--plugin alpha assembly failed (rc=$rc): $out"
fi

out="$(bash "$SUT" --root "$TMP" --all 2>&1)"
rc=$?
if [[ $rc -eq 0 && -f "$TMP/.dist/plugins/beta/lib/util.mjs" && ! -L "$TMP/.dist/plugins/alpha/scripts/helper.sh" ]]; then
  ok "--all assembles every plugin with real files and zero symlinks"
else
  fail "--all assembly failed (rc=$rc): $out"
fi

out="$(bash "$SUT" --root "$TMP" --all --out-dir . 2>&1)"
rc=$?
if [[ $rc -eq 2 && -f "$TMP/plugins/alpha/.claude-plugin/plugin.json" && -f "$TMP/plugins/beta/.claude-plugin/plugin.json" ]]; then
  ok "--out-dir . exits 2 and leaves source plugins intact"
else
  fail "--out-dir . should exit 2 without touching sources (rc=$rc): $out"
fi

rm -rf "$TMP/.dist"
printf 'keep-me\n' >"$EXTERNAL_TMP/sentinel.txt"
ln -s "$EXTERNAL_TMP" "$TMP/.dist"
out="$(bash "$SUT" --root "$TMP" --all 2>&1)"
rc=$?
if [[ $rc -eq 2 && -f "$EXTERNAL_TMP/sentinel.txt" && ! -d "$EXTERNAL_TMP/plugins" ]]; then
  ok "symlinked .dist pointing outside checkout is refused without modifying target"
else
  fail "symlinked .dist should exit 2 without touching external target (rc=$rc): $out"
fi
rm -f "$TMP/.dist"

mkdir -p "$TMP/plugins/alpha/lib"
printf 'committed copy\n' >"$TMP/plugins/alpha/lib/util.mjs"
out="$(bash "$SUT" --root "$TMP" --check --strict-no-committed-copies 2>&1)"
rc=$?
if [[ $rc -eq 1 ]] && grep -q 'committed bundle copy must not exist on main' <<<"$out"; then
  ok "--check --strict-no-committed-copies rejects committed copies"
else
  fail "--strict-no-committed-copies should fail (rc=$rc): $out"
fi
rm -rf "$TMP/plugins/alpha/lib"

ln -s "$TMP/lib/helper.sh" "$TMP/plugins/beta/bad-link.sh"
out="$(bash "$SUT" --root "$TMP" --plugin beta 2>&1)"
rc=$?
if [[ $rc -eq 2 ]] && grep -q 'symbolic link' <<<"$out"; then
  ok "assembler refuses symlinks inside plugin source directories"
else
  fail "symlink refusal failed (rc=$rc): $out"
fi
rm -f "$TMP/plugins/beta/bad-link.sh"

git_init_test_repo "$TMP"
printf '.env\n.dist\n' >"$TMP/.gitignore"
git_test_config "$TMP" add .gitignore lib scripts plugins
git_test_config "$TMP" commit -q -m "seed"
printf 'SECRET=do-not-bundle\n' >"$TMP/plugins/alpha/.env"
out="$(bash "$SUT" --root "$TMP" --plugin alpha 2>&1)"
rc=$?
if [[ $rc -eq 0 && ! -e "$TMP/.dist/plugins/alpha/.env" && -f "$TMP/.dist/plugins/alpha/hooks/run.sh" ]]; then
  ok "git-backed assembly excludes gitignored/untracked files from .dist"
else
  fail "gitignored file leaked into .dist (rc=$rc): $out"
fi

out="$(bash "$SUT" --root "$TMP" --unknown-flag 2>&1)"
rc=$?
if [[ $rc -eq 2 ]]; then
  ok "unknown flag exits 2"
else
  fail "unknown flag should exit 2 (rc=$rc): $out"
fi

printf '#!/usr/bin/env bash\necho companion-part\n' >"$TMP/lib/helper-part.sh"
chmod +x "$TMP/lib/helper-part.sh"
printf 'lib/helper.sh lib/helper-part.sh\n' >"$TMP/scripts/plugin-bundle-parts.txt"

out="$(bash "$SUT" --root "$TMP" --check 2>&1)"
rc=$?
if [[ $rc -eq 0 ]] && grep -q '4 entries verified' <<<"$out"; then
  ok "--check expands companion parts from plugin-bundle-parts.txt"
else
  fail "--check should verify 4 expanded entries (rc=$rc): $out"
fi

out="$(bash "$SUT" --root "$TMP" --print-manifest 2>&1)"
rc=$?
if [[ $rc -eq 0 ]] && grep -q $'^src\tlib/helper-part.sh$' <<<"$out" && grep -q $'^copy\tplugins/alpha/scripts/helper-part.sh$' <<<"$out"; then
  ok "--print-manifest emits expanded companion part src/copy rows"
else
  fail "--print-manifest missing companion part rows (rc=$rc): $out"
fi

out="$(bash "$SUT" --root "$TMP" --plugin alpha 2>&1)"
rc=$?
if [[ $rc -eq 0 && -f "$TMP/.dist/plugins/alpha/scripts/helper-part.sh" && -x "$TMP/.dist/plugins/alpha/scripts/helper-part.sh" ]]; then
  ok "--plugin alpha materializes companion part beside parent preserving +x"
else
  fail "companion part materialization failed (rc=$rc): $out"
fi

mkdir -p "$TMP/plugins/alpha/scripts"
printf 'committed part\n' >"$TMP/plugins/alpha/scripts/helper-part.sh"
out="$(bash "$SUT" --root "$TMP" --check --strict-no-committed-copies 2>&1)"
rc=$?
if [[ $rc -eq 1 ]] && grep -q 'plugins/alpha/scripts/helper-part.sh' <<<"$out"; then
  ok "--check --strict-no-committed-copies rejects committed companion part copy"
else
  fail "--strict-no-committed-copies should reject committed part copy (rc=$rc): $out"
fi
rm -rf "$TMP/plugins/alpha/scripts"

test_harness::report
