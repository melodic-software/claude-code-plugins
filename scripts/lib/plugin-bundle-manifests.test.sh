#!/usr/bin/env bash
# test-scope: scripts/lib/plugin-bundle-manifests.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=test-harness.sh
. "$SCRIPT_DIR/test-harness.sh"
# shellcheck source=plugin-bundle-manifests.sh
. "$SCRIPT_DIR/plugin-bundle-manifests.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

if plugin_bundle_manifests::exists "$TMP_ROOT"; then
  fail "empty root should not report primary manifests"
else
  ok "empty root reports no primary manifests"
fi

mkdir -p "$TMP_ROOT/scripts/plugin-bundles.d"
printf '# comment only\n\n' >"$TMP_ROOT/scripts/plugin-bundles.d/b.txt"
if plugin_bundle_manifests::exists "$TMP_ROOT" && ! plugin_bundle_manifests::has_entries "$TMP_ROOT"; then
  ok "comment-only manifest exists but has no active entries"
else
  fail "comment-only manifest existence/entries check failed"
fi

printf '# comment only\n' >"$TMP_ROOT/scripts/shared-copies.txt"
if ! plugin_bundle_manifests::has_entries "$TMP_ROOT"; then
  ok "a comment-only legacy manifest is not active"
else
  fail "a comment-only legacy manifest must not be active"
fi
printf 'lib/l.sh plugins/legacy/lib/l.sh\n' >"$TMP_ROOT/scripts/shared-copies.txt"
if plugin_bundle_manifests::has_entries "$TMP_ROOT" && [[ "$(plugin_bundle_manifests::list "$TMP_ROOT")" != *shared-copies.txt* ]]; then
  ok "an entry in the legacy manifest alone is active, and list still names primary manifests only"
else
  fail "a legacy manifest entry must make assembly active"
fi
rm "$TMP_ROOT/scripts/shared-copies.txt"

printf 'lib/a.sh plugins/alpha/lib/a.sh\n' >"$TMP_ROOT/scripts/plugin-bundles.d/a.txt"
printf 'ignored\n' >"$TMP_ROOT/scripts/plugin-bundles.d/README.md"
listed="$(plugin_bundle_manifests::list "$TMP_ROOT")"
expected="$TMP_ROOT/scripts/plugin-bundles.d/a.txt"$'\n'"$TMP_ROOT/scripts/plugin-bundles.d/b.txt"
if [[ "$listed" == "$expected" ]] && plugin_bundle_manifests::has_entries "$TMP_ROOT"; then
  ok "lists sorted *.txt manifests and detects active entries"
else
  fail "unexpected list='$listed'"
fi

combined="$(plugin_bundle_manifests::cat "$TMP_ROOT" | grep -v '^#' | grep -v '^$')"
if [[ "$combined" == "lib/a.sh plugins/alpha/lib/a.sh" ]]; then
  ok "cat streams active entries from plugin-bundles.d"
else
  fail "unexpected combined='$combined'"
fi

printf 'lib/root.sh plugins/root/lib/root.sh\n' >"$TMP_ROOT/scripts/plugin-bundles.txt"
listed_both="$(plugin_bundle_manifests::list "$TMP_ROOT")"
expected_both="$TMP_ROOT/scripts/plugin-bundles.txt"$'\n'"$TMP_ROOT/scripts/plugin-bundles.d/a.txt"$'\n'"$TMP_ROOT/scripts/plugin-bundles.d/b.txt"
if [[ "$listed_both" == "$expected_both" ]]; then
  ok "list orders optional plugin-bundles.txt ahead of sorted plugin-bundles.d/*.txt"
else
  fail "unexpected listed_both='$listed_both'"
fi

combined_both="$(plugin_bundle_manifests::cat "$TMP_ROOT" | grep -v '^#' | grep -v '^$')"
expected_cat_both="lib/root.sh plugins/root/lib/root.sh"$'\n'"lib/a.sh plugins/alpha/lib/a.sh"
if [[ "$combined_both" == "$expected_cat_both" ]]; then
  ok "cat streams optional plugin-bundles.txt ahead of plugin-bundles.d/*.txt"
else
  fail "unexpected combined_both='$combined_both'"
fi

test_harness::report
