#!/usr/bin/env bash
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SELF_DIR/check-cross-plugin-source-drift.sh"

# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"
# shellcheck source=lib/fixture-tree.sh
. "$SELF_DIR/lib/fixture-tree.sh"

f=""

new_fixture() {
  fixture_tree::build "$1" --sut "$SCRIPT" --plugins
}

plugin_file() {
  local fixture="$1" plugin="$2" rel="$3" content="$4"
  mkdir -p "$(dirname "$fixture/plugins/$plugin/$rel")"
  printf '%s' "$content" >"$fixture/plugins/$plugin/$rel"
}

registry() {
  local fixture="$1"
  shift
  printf '%s\n' "$@" >"$fixture/scripts/cross-plugin-source-registry.txt"
}

run_check() (
  cd "$1" && bash scripts/check-cross-plugin-source-drift.sh --check
)

run_discover() (
  cd "$1" && bash scripts/check-cross-plugin-source-drift.sh
)

expect_check_fails() {
  local label="$1" pattern="$2" out
  if out="$(run_check "$f" 2>&1)"; then
    fail "$label: --check should fail, got success: $out"
  elif grep -q "$pattern" <<<"$out"; then
    ok "$label"
  else
    fail "$label: expected '$pattern' in output, got: $out"
  fi
}

expect_exit_2() {
  local label="$1" pattern="$2" forbidden="${3:-}" out rc
  out="$(run_check "$f" 2>&1)"
  rc=$?
  if ((rc == 2)) && grep -q "$pattern" <<<"$out" && [[ -z "$forbidden" || "$out" != *"$forbidden"* ]]; then
    ok "$label"
  else
    fail "$label: expected exit 2 and '$pattern'${forbidden:+ without $forbidden}, got rc=$rc: $out"
  fi
}

new_fixture f
plugin_file "$f" alpha hooks/shared.sh "same content"
plugin_file "$f" beta hooks/shared.sh "same content"
registry "$f" "hooks/shared.sh"
if out="$(run_check "$f" 2>&1)"; then
  ok "registered identical cluster passes --check"
else
  fail "registered identical cluster should pass --check, got: $out"
fi

new_fixture f
plugin_file "$f" alpha hooks/new-shared.sh "same content"
plugin_file "$f" beta hooks/new-shared.sh "same content"
expect_check_fails "unregistered identical cluster fails --check with UNREGISTERED" "UNREGISTERED"

new_fixture f
plugin_file "$f" alpha hooks/shared.sh "version one"
plugin_file "$f" beta hooks/shared.sh "version two -- drifted"
registry "$f" "hooks/shared.sh"
expect_check_fails "drifted registered cluster fails --check with DRIFTED" "DRIFTED"

new_fixture f
plugin_file "$f" alpha hooks/shared.sh "only one copy left"
registry "$f" "hooks/shared.sh"
expect_check_fails "registry entry with <2 copies fails --check under the shared STALE BASELINE prefix" "STALE BASELINE: .*: 'hooks/shared.sh' no longer appears in 2+ plugins"

new_fixture f
plugin_file "$f" alpha hooks/shared.sh "identical"
plugin_file "$f" beta hooks/shared.sh "identical"
printf 'hooks/shared.sh' >"$f/scripts/cross-plugin-source-registry.txt"
if out="$(run_check "$f" 2>&1)"; then
  ok "a final registry entry with no trailing newline is loaded"
else
  fail "unterminated final registry entry should be loaded, got: $out"
fi

new_fixture f
plugin_file "$f" alpha SKILL.md "alpha's own content"
plugin_file "$f" beta SKILL.md "beta's own, totally different"
plugin_file "$f" alpha README.md "alpha readme"
plugin_file "$f" beta README.md "beta readme"
if out="$(run_check "$f" 2>&1)"; then
  ok "per-plugin-by-design files (SKILL.md, README.md) never flagged"
else
  fail "expected --check to pass with no shared-copy candidates, got: $out"
fi

new_fixture f
plugin_file "$f" alpha hooks/shared.sh "same"
plugin_file "$f" beta hooks/shared.sh "same"
plugin_file "$f" alpha reference/per-plugin.md "alpha version"
plugin_file "$f" beta reference/per-plugin.md "beta version"
registry "$f" "hooks/shared.sh"
out="$(run_discover "$f" 2>&1)"
if grep -q "IDENTICAL.*hooks/shared.sh.*\[registered\]" <<<"$out"; then
  ok "discover tags a registered identical cluster"
else
  fail "expected discover to tag hooks/shared.sh as IDENTICAL + [registered], got: $out"
fi
if grep -q "DIFFERS.*reference/per-plugin.md" <<<"$out"; then
  ok "discover lists a differing cluster without failing"
else
  fail "expected discover to list reference/per-plugin.md as DIFFERS, got: $out"
fi

new_fixture f
plugin_file "$f" alpha hooks/only-here.sh "content"
if out="$(run_check "$f" 2>&1)"; then
  ok "a file carried by only one plugin is never treated as a cluster"
else
  fail "single-plugin file should not trigger --check failure, got: $out"
fi

new_fixture f
plugin_file "$f" alpha "hooks/shared file.sh" "same"
plugin_file "$f" beta "hooks/shared file.sh" "same"
registry "$f" "hooks/shared file.sh"
if out="$(run_discover "$f" 2>&1)"; then
  hits="$(grep -c 'shared file\.sh' <<<"$out" || true)"
  if [[ "$hits" == "1" ]] &&
    grep -q 'IDENTICAL.*hooks/shared file\.sh  (plugins: alpha beta) \[registered\]' <<<"$out"; then
    ok "discover lists a space-bearing cluster path exactly once, naming both plugins"
  else
    fail "expected ONE IDENTICAL line for 'hooks/shared file.sh' naming alpha and beta (saw $hits), got: $out"
  fi
else
  fail "discover should exit 0 on a space-bearing cluster path, got: $out"
fi
if out="$(run_check "$f" 2>&1)"; then
  ok "--check accepts a registered identical space-bearing cluster"
else
  fail "--check should pass for a registered identical space-bearing cluster, got: $out"
fi

new_fixture f
plugin_file "$f" alpha hooks/only-here.sh "content"
if out="$(run_discover "$f" 2>&1)"; then
  if [[ -z "$out" ]]; then
    ok "discover on a cluster-free tree exits 0 and prints nothing"
  else
    fail "discover on a cluster-free tree should print nothing, got: $out"
  fi
else
  fail "discover on a cluster-free tree should exit 0, got: $out"
fi

new_fixture f
plugin_file "$f" alpha hooks/shared.sh "same"
plugin_file "$f" beta hooks/shared.sh "same"
registry "$f" "hooks/shared.sh" "lib/shared.sh -> plugins/*/hooks/shared.sh"
if out="$(run_check "$f" 2>&1)"; then
  if grep -q 'REGISTRY STALE' <<<"$out"; then
    fail "a cluster line must not be reported stale, got: $out"
  else
    ok "--check skips a cluster line instead of registering it"
  fi
else
  fail "--check should pass with a cluster line beside a registered path, got: $out"
fi
if out="$(run_discover "$f" 2>&1)"; then
  if grep -q ' -> ' <<<"$out"; then
    fail "discover must not list a cluster line, got: $out"
  else
    ok "discover leaves a cluster line out of the inventory"
  fi
else
  fail "discover should exit 0 with a cluster line in the registry, got: $out"
fi

fake_sha256sum() {
  mkdir -p "$1/bin"
  printf '#!/usr/bin/env bash\n%s\n' "$2" >"$1/bin/sha256sum"
  chmod +x "$1/bin/sha256sum"
}
real_sha256sum="$(command -v sha256sum)"

new_fixture f
plugin_file "$f" alpha hooks/shared.sh "version one"
plugin_file "$f" beta hooks/shared.sh "version two -- drifted"
registry "$f" "hooks/shared.sh"
fake_sha256sum "$f" "exec '$real_sha256sum' --binary \"\$@\""
PATH="$f/bin:$PATH" expect_check_fails "binary-mode sha256sum output still reports a drifted cluster as DRIFTED" "DRIFTED"

new_fixture f
plugin_file "$f" alpha hooks/new-shared.sh "same content"
plugin_file "$f" beta hooks/new-shared.sh "same content"
fake_sha256sum "$f" "echo 'sha256sum: boom' >&2; exit 1"
PATH="$f/bin:$PATH" expect_exit_2 "a failing sha256sum exits 2 with a hashing-failure message, not UNREGISTERED" "sha256sum failed" UNREGISTERED

new_fixture f
plugin_file "$f" alpha hooks/new-shared.sh "same content"
plugin_file "$f" beta hooks/new-shared.sh "same content"
fake_sha256sum "$f" "exit 0"
PATH="$f/bin:$PATH" expect_exit_2 "a path with no hash exits 2 instead of comparing equal to another" "no hash for" UNREGISTERED

new_fixture f
plugin_file "$f" alpha hooks/shared.sh "same"
printf 'BEGIN {\n' >"$f/scripts/lib/plugin-file-clusters.awk"
expect_exit_2 "a syntax error in the clustering program exits 2, not 1" "no verdict is available"

new_fixture f
plugin_file "$f" alpha hooks/shared.sh "same"
printf 'not a git directory\n' >"$f/.git"
expect_exit_2 "a failing git ls-files exits 2, not git's own status" "no verdict is available"

REGISTRY="$SELF_DIR/cross-plugin-source-registry.txt"
if [[ ! -f "$REGISTRY" ]]; then
  fail "production registry missing at $REGISTRY"
else
  bad="$(awk '
    /^[[:space:]]*#/ { block = block $0 "\n"; next }
    /^[[:space:]]*$/ { next }
    {
      if (block !~ /Dedicated check:/ && block !~ /No dedicated check/) {
        print $0 " (missing Dedicated check / No dedicated check annotation)"
      } else if (block ~ /No dedicated check/ && block !~ /Canonical copy:/) {
        print $0 " (No dedicated check without Canonical copy)"
      }
      block = ""
    }
  ' "$REGISTRY")"
  if [[ -z "$bad" ]]; then
    ok "production registry documents enforcement for every cluster"
  else
    fail "registry policy gaps:${bad}"
  fi
fi

test_harness::report
