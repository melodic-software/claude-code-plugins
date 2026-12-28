#!/usr/bin/env bash
# test-scope: scripts/ensure-assembled-plugins.sh scripts/assemble-plugins.sh scripts/plugin-bundles/package.json scripts/plugin-bundles/assembler.ts scripts/plugin-bundles/adapters.ts scripts/plugin-bundles/cli.ts scripts/plugin-bundles/bundle-manifest.ts scripts/plugin-bundles/dist-path-normalizer.ts scripts/plugin-bundles/ports.ts scripts/lib/* scripts/test-git-helpers.sh scripts/plugin-bundles/regular-file.ts scripts/plugin-bundles/shared-sources.ts

set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
unset RUNNER_TEMP USE_ASSEMBLED_PLUGINS PLUGIN_TEST_ASSEMBLED_ROOT

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=test-git-helpers.sh
. "$SCRIPT_DIR/test-git-helpers.sh"

PASS=0
FAIL=0

ok() {
  echo "ok: $1"
  PASS=$((PASS + 1))
}

bad() {
  echo "FAIL: $1" >&2
  FAIL=$((FAIL + 1))
}

TMP_ROOT="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP_ROOT"' EXIT

repo="$TMP_ROOT/repo"
mkdir -p "$repo/lib" "$repo/plugins/alpha/.claude-plugin" "$repo/plugins/alpha/scripts" \
  "$repo/scripts/plugin-bundles"
git_test_config "$repo" init -q -b main
cp "$SCRIPT_DIR"/{assemble-plugins.sh,ensure-assembled-plugins.sh} "$repo/scripts/"
cp -R "$SCRIPT_DIR/lib" "$repo/scripts/lib"
cp "$SCRIPT_DIR"/plugin-bundles/{package.json,cli.ts,assembler.ts,adapters.ts,bundle-manifest.ts,dist-path-normalizer.ts,ports.ts,regular-file.ts,shared-sources.ts} \
  "$repo/scripts/plugin-bundles/"
chmod +x "$repo/scripts/assemble-plugins.sh" "$repo/scripts/ensure-assembled-plugins.sh"

VER_A=$'#!/usr/bin/env bash\necho alpha-version-one-complete-payload\n'
VER_B=$'#!/usr/bin/env bash\necho alpha-version-two-complete-payload\n'
printf '%s' "$VER_A" >"$repo/plugins/alpha/scripts/run.sh"
chmod +x "$repo/plugins/alpha/scripts/run.sh"
printf '#!/usr/bin/env bash\necho shared\n' >"$repo/lib/shared.sh"
chmod +x "$repo/lib/shared.sh"
printf 'lib/shared.sh plugins/alpha/lib/shared.sh\n' >"$repo/scripts/plugin-bundles.txt"
printf '{"name":"alpha","version":"1.0.0"}\n' >"$repo/plugins/alpha/.claude-plugin/plugin.json"
printf '.dist/\n' >"$repo/.gitignore"
git_test_config "$repo" add -A
git_test_config "$repo" commit -qm init

cd "$repo" || exit 2

resolved=$(bash scripts/ensure-assembled-plugins.sh --resolve plugins/alpha/scripts/run.sh) || {
  bad "initial --resolve failed"
  exit 1
}

if [[ -f "$resolved" ]]; then
  ok "initial --resolve returns an existing file"
else
  bad "initial --resolve returned missing path: $resolved"
fi

(
  for _ in 1 2 3 4 5 6; do
    bash scripts/ensure-assembled-plugins.sh --resolve plugins/alpha/scripts/run.sh >/dev/null || exit 1
  done
) &
bg=$!
n=0
miss=0
while kill -0 "$bg" 2>/dev/null; do
  n=$((n + 1))
  [[ -f "$resolved" ]] || miss=$((miss + 1))
done
if wait "$bg" && ((miss == 0 && n > 0)); then
  ok "parallel --resolve kept resolved file readable ($miss of $n misses)"
else
  bad "parallel --resolve missed file ($miss of $n misses)"
fi

(
  for i in 1 2 3 4 5 6; do
    if ((i % 2 == 1)); then
      printf '%s' "$VER_B" >"$repo/plugins/alpha/scripts/run.sh"
    else
      printf '%s' "$VER_A" >"$repo/plugins/alpha/scripts/run.sh"
    fi
    bash scripts/ensure-assembled-plugins.sh --resolve plugins/alpha/scripts/run.sh >/dev/null || exit 1
  done
) &
bg=$!
n=0
miss=0
torn=0
while kill -0 "$bg" 2>/dev/null; do
  n=$((n + 1))
  if ! content=$(cat "$resolved" 2>/dev/null); then
    miss=$((miss + 1))
  elif [[ "$content"$'\n' != "$VER_A" && "$content"$'\n' != "$VER_B" ]]; then
    torn=$((torn + 1))
  fi
done
if wait "$bg" && ((miss == 0 && torn == 0 && n > 0)); then
  ok "parallel modifying rebuild kept resolved file readable and atomic ($miss misses, $torn torn of $n reads)"
else
  bad "parallel modifying rebuild saw defect ($miss misses, $torn torn of $n reads)"
fi

echo
echo "ensure-assembled-plugins: $PASS passed, $FAIL failed"
((FAIL == 0))
