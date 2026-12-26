#!/usr/bin/env bash
# test-scope: scripts/ensure-assembled-plugins.sh scripts/assemble-plugins.sh scripts/plugin-bundles/assembler.ts scripts/plugin-bundles/adapters.ts scripts/plugin-bundles/cli.ts scripts/plugin-bundles/bundle-manifest.ts scripts/plugin-bundles/ports.ts scripts/lib/plugin-bundle-manifests.sh scripts/plugin-bundles.d/*.txt

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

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

cd "$REPO_ROOT" || exit 2

resolved=$(bash scripts/ensure-assembled-plugins.sh --resolve plugins/testing/scripts/resolve-config.sh) || {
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
    bash scripts/ensure-assembled-plugins.sh --resolve plugins/testing/scripts/resolve-config.sh >/dev/null || exit 1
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

digest_stamp="$REPO_ROOT/.dist/test-root/.plugin-digests/testing.sha256"
(
  for _ in 1 2 3 4; do
    rm -f "$digest_stamp"
    bash scripts/ensure-assembled-plugins.sh --resolve plugins/testing/scripts/resolve-config.sh >/dev/null || exit 1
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
  ok "parallel forced rebuild kept resolved file readable ($miss of $n misses)"
else
  bad "parallel forced rebuild missed file ($miss of $n misses)"
fi

echo
echo "ensure-assembled-plugins: $PASS passed, $FAIL failed"
((FAIL == 0))
