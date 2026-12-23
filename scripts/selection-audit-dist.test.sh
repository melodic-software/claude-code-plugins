#!/usr/bin/env bash
# test-scope: scripts/selection-audit.sh scripts/affected-tests.sh scripts/ensure-assembled-plugins.sh scripts/assemble-plugins.sh scripts/plugin-bundles/package.json scripts/plugin-bundles/cli.ts scripts/plugin-bundles/assembler.ts scripts/plugin-bundles/adapters.ts scripts/plugin-bundles/bundle-manifest.ts scripts/plugin-bundles/ports.ts scripts/lib/* scripts/test-git-helpers.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
unset RUNNER_TEMP

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SELF_DIR/.." && pwd)"
AUDIT="$SELF_DIR/selection-audit.sh"

# shellcheck source=test-git-helpers.sh
. "$SELF_DIR/test-git-helpers.sh"
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

make_bundle_repo() {
  local dir="$1"
  mkdir -p "$dir/lib" "$dir/plugins/alpha/.claude-plugin" "$dir/plugins/alpha/hooks" \
    "$dir/scripts/plugin-bundles" "$dir/.github/workflows"
  git_test_config "$dir" init -q -b main
  cp "$SELF_DIR/assemble-plugins.sh" "$dir/scripts/assemble-plugins.sh"
  cp "$SELF_DIR/ensure-assembled-plugins.sh" "$dir/scripts/ensure-assembled-plugins.sh"
  cp "$SELF_DIR/affected-tests.sh" "$dir/scripts/affected-tests.sh"
  cp -R "$SELF_DIR/lib" "$dir/scripts/lib"
  cp "$SELF_DIR/plugin-bundles/package.json" "$dir/scripts/plugin-bundles/package.json"
  cp "$SELF_DIR/plugin-bundles/cli.ts" "$dir/scripts/plugin-bundles/cli.ts"
  cp "$SELF_DIR/plugin-bundles/assembler.ts" "$dir/scripts/plugin-bundles/assembler.ts"
  cp "$SELF_DIR/plugin-bundles/adapters.ts" "$dir/scripts/plugin-bundles/adapters.ts"
  cp "$SELF_DIR/plugin-bundles/bundle-manifest.ts" "$dir/scripts/plugin-bundles/bundle-manifest.ts"
  cp "$SELF_DIR/plugin-bundles/ports.ts" "$dir/scripts/plugin-bundles/ports.ts"
  chmod +x "$dir/scripts/assemble-plugins.sh" "$dir/scripts/ensure-assembled-plugins.sh"
  printf '%s\n' '#!/usr/bin/env bash' 'echo shared-ok' >"$dir/lib/shared.sh"
  chmod +x "$dir/lib/shared.sh"
  printf 'lib/shared.sh plugins/alpha/lib/shared.sh\n' >"$dir/scripts/plugin-bundles.txt"
  printf 'README.md\n' >"$dir/scripts/affected-tests-no-suite.txt"
  printf '{"name":"alpha","version":"1.0.0"}\n' >"$dir/plugins/alpha/.claude-plugin/plugin.json"
  cat <<'EOF' >"$dir/plugins/alpha/hooks/run.sh"
#!/usr/bin/env bash
PLUGIN_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
"$PLUGIN_ROOT/lib/shared.sh"
EOF
  chmod +x "$dir/plugins/alpha/hooks/run.sh"
  cat <<'EOF' >"$dir/plugins/alpha/hooks/run.test.sh"
#!/usr/bin/env bash
HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
out="$("$HOOK_DIR/run.sh")"
[[ "$out" == "shared-ok" ]]
EOF
  chmod +x "$dir/plugins/alpha/hooks/run.test.sh"
  cat <<'EOF' >"$dir/.github/workflows/pr-require-checks.yml"
          if grep -q '^UNMAPPED:' "$err"; then
            scripts/run-plugin-tests.sh --jobs 3
          else
            exit 1
          fi
EOF
  cat <<'EOF' >"$dir/scripts/run-plugin-tests.sh"
#!/usr/bin/env bash
[[ "$1" == --list ]] || exit 2
printf '%s\n' plugins/alpha/hooks/run.test.sh
EOF
  chmod +x "$dir/scripts/run-plugin-tests.sh"
  printf '.dist/\n' >"$dir/.gitignore"
  git_test_config "$dir" add -A
  git_test_config "$dir" commit -qm init
}

repo="$TMP_ROOT/bundle-repo"
make_bundle_repo "$repo"

if (cd "$repo" && bash scripts/ensure-assembled-plugins.sh --should-use) &&
  ! (cd "$repo" && USE_ASSEMBLED_PLUGINS=0 bash scripts/ensure-assembled-plugins.sh --should-use); then
  ok "ensure-assembled-plugins.sh auto-enables when scripts/plugin-bundles.txt exists and respects USE_ASSEMBLED_PLUGINS=0"
else
  fail "ensure-assembled-plugins.sh --should-use behavior mismatch"
fi

printf 'plugins/alpha/hooks/run.test.sh\n' >"$TMP_ROOT/suites.txt"
if (cd "$repo" && bash scripts/ensure-assembled-plugins.sh --from-suites "$TMP_ROOT/suites.txt") &&
  [[ -x "$repo/.dist/plugins/alpha/lib/shared.sh" && -x "$repo/.dist/plugins/alpha/hooks/run.test.sh" ]]; then
  ok "ensure-assembled-plugins.sh --from-suites assembles needed plugins into .dist/"
else
  fail "ensure-assembled-plugins.sh --from-suites failed to assemble plugins/alpha"
fi

rm -rf "$repo/.dist"
if (cd "$repo" && bash scripts/ensure-assembled-plugins.sh --from-words "scripts/other plugins/alpha/hooks") &&
  [[ -x "$repo/.dist/plugins/alpha/lib/shared.sh" ]]; then
  ok "ensure-assembled-plugins.sh --from-words parses whitespace-separated paths cleanly"
else
  fail "ensure-assembled-plugins.sh --from-words failed to assemble plugins/alpha"
fi

real="$(cd "$repo" && pwd -P)"
cat >"$TMP_ROOT/dist.strace" <<EOF
100 openat(AT_FDCWD<$real>, ".dist/plugins/alpha/lib/shared.sh", O_RDONLY) = 3<$real/.dist/plugins/alpha/lib/shared.sh>
100 openat(AT_FDCWD<$real>, ".dist/plugins/alpha/hooks/run.sh", O_RDONLY) = 4<$real/.dist/plugins/alpha/hooks/run.sh>
100 openat(AT_FDCWD<$real>, "plugins/alpha/hooks/run.sh", O_RDONLY) = 5<$real/plugins/alpha/hooks/run.sh>
EOF
got_reads="$(bash "$AUDIT" reads "$TMP_ROOT/dist.strace" "$repo" 2>&1)"
want_reads=$'lib/shared.sh\nplugins/alpha/hooks/run.sh'
if [[ "$got_reads" == "$want_reads" ]]; then
  ok "selection-audit reads normalizes .dist/ canonical copies to lib/... and source files to plugins/..."
else
  fail "selection-audit reads: got [$got_reads] want [$want_reads]"
fi

fanout="$(cd "$repo" && bash scripts/affected-tests.sh --print-fanout lib/shared.sh 2>&1)"
if [[ "$fanout" == "plugins/alpha/lib/shared.sh" ]]; then
  ok "affected-tests.sh discovers scripts/assemble-plugins.sh --print-manifest with zero committed copies"
else
  fail "affected-tests.sh --print-fanout lib/shared.sh: got [$fanout]"
fi

selected="$(cd "$repo" && bash scripts/affected-tests.sh -- lib/shared.sh 2>&1)"
if [[ "$selected" == "plugins/alpha/hooks/run.test.sh" ]]; then
  ok "affected-tests.sh fans out canonical lib/shared.sh change to plugin test suite without committed copy"
else
  fail "affected-tests.sh -- lib/shared.sh: got [$selected]"
fi

if strace -qq -o /dev/null -e trace=openat true >/dev/null 2>&1; then
  rm -rf "$repo/.dist"
  rc=0
  trace_out="$(cd "$repo" && bash "$AUDIT" trace --strict --out "$TMP_ROOT/trace-out" plugins/alpha/hooks/run.test.sh 2>&1)" || rc=$?
  if ((rc == 0)) && grep -q 'No gap:' <<<"$trace_out" && [[ -x "$repo/.dist/plugins/alpha/lib/shared.sh" ]]; then
    ok "selection-audit trace --strict auto-assembles .dist/ and passes with 0 gaps"
  else
    fail "selection-audit trace --strict on .dist/ suite failed (rc=$rc): $trace_out"
  fi
else
  fail "strace missing; cannot test selection-audit trace on .dist/"
fi

dup_count="$(cd "$REPO_ROOT" && bash scripts/affected-tests.sh --print-fanout lib/check-retirements.sh | sort | uniq -d | wc -l)"
if ((dup_count == 0)); then
  ok "affected-tests.sh deduplicates manifest fan-out while both sync-shared-copies.sh and assemble-plugins.sh exist"
else
  fail "affected-tests.sh emitted duplicate fan-out lines ($dup_count)"
fi

test_harness::report
