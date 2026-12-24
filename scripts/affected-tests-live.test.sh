#!/usr/bin/env bash
# test-scope: scripts/affected-tests-live.sh scripts/lib/plugin-bundle-manifests.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh" || exit 2

tmp="$(mktemp -d)" || exit 2
trap 'rm -rf "$tmp"' EXIT
checkout="$tmp/checkout"
mkdir -p "$checkout/scripts/lib" "$checkout/.github" "$checkout/plugins" || exit 2
cp "$SELF_DIR/affected-tests-live.sh" "$checkout/scripts/" || exit 2
cp "$SELF_DIR/lib/test-harness.sh" "$checkout/scripts/lib/" || exit 2
cp "$SELF_DIR/lib/plugin-bundle-manifests.sh" "$checkout/scripts/lib/" || exit 2
printf '#!/usr/bin/env bash\n' >"$checkout/scripts/sync-shared-copies.sh"
cat >"$checkout/scripts/affected-tests.sh" <<'STUB'
#!/usr/bin/env bash
classify() { [[ "$1" != .github/* ]] || echo "$STUB_CLASS: $1 (stub)"; }
if [[ "${1:-}" != --each-from ]]; then
  classify "${!#}" >&2
  exit 0
fi
while IFS=: read -r key file; do
  : >"$4/$key.out"
  classify "$file" >"$4/$key.err"
done <"$2"
STUB

run_with_class() { STUB_CLASS="$1" bash "$checkout/scripts/affected-tests-live.sh" 2>&1; }

touch "$tmp/before"
find "$checkout" -type d -exec touch -t 200001010000 {} +
output="$(run_with_class no-suite)"
changed="$(find "$checkout" -type d -newer "$tmp/before")"
if [[ -z "$changed" ]]; then
  ok "no directory of the checkout gains or loses a file while the script runs"
else
  fail "a file came or went during the run in: $changed"
fi

if [[ "$output" == *"ok: .github YAML stays a recorded no-suite class"* ]]; then
  ok "a .github YAML in the recorded no-suite class passes"
else
  fail "a .github YAML in the recorded no-suite class should pass: $output"
fi

for class in deleted UNMAPPED; do
  output="$(run_with_class "$class")"
  if [[ "$output" == *"FAIL: .github YAML should be a recorded no-suite class"* ]]; then
    ok "a .github YAML reported as $class fails"
  else
    fail "a .github YAML reported as $class should fail: $output"
  fi
done

test_harness::report
