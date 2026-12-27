#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/plan-shell-shards.sh scripts/lib/shell-portability-scope.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/plan-shell-shards.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/repo/scripts/lib"
cp "$ROOT/scripts/lib/shell-portability-scope.sh" "$TMP/repo/scripts/lib/"
for i in 1 2 3 4; do
  printf '#!/usr/bin/env bash\necho %s\n' "$i" >"$TMP/repo/scripts/ext$i"
done
cat >"$TMP/repo/scripts/select-shell-lint-files.sh" <<'EOF'
#!/usr/bin/env bash
case "${MODE:-small}" in
  small) printf 'scripts/a.sh\nscripts/b.sh\n' ;;
  whole) exit 0 ;;
  fail) exit 1 ;;
  large)
    for i in 1 2 3 4; do printf 'scripts/f%s.sh\n' "$i"; done
    ;;
  non_shell_large)
    printf 'scripts/a.sh\n'
    for i in 1 2 3 4 5; do printf 'docs/doc%s.md\n' "$i"; done
    ;;
  extensionless_large)
    for i in 1 2 3 4; do printf 'scripts/ext%s\n' "$i"; done
    ;;
esac
EOF
chmod +x "$TMP/repo/scripts/select-shell-lint-files.sh"

run_case() {
  local mode="$1" want="$2" label="$3" threshold="${4:-400}"
  : >"$TMP/out"
  (cd "$TMP/repo" && MODE="$mode" SHELL_SHARD_THRESHOLD="$threshold" DIFF_BASE="abc" GITHUB_OUTPUT="$TMP/out" bash "$SCRIPT")
  local rc=$?
  local got
  got="$(sed -n 's/^partitions=//p' "$TMP/out")"
  if [[ "$rc" -eq 0 && "$got" == "$want" ]]; then
    ok "$label"
  else
    bad "$label" "rc=$rc got=$got want=$want"
  fi
}

run_case small '["1/1"]' "small changed-files diff uses 1 shard"
run_case whole '["1/4","2/4","3/4","4/4"]' "whole-tree fallback uses 4 shards"
run_case fail '["1/4","2/4","3/4","4/4"]' "selector failure falls back to 4 shards"
run_case large '["1/4","2/4","3/4","4/4"]' "diff meeting shard threshold uses 4 shards" 4
run_case non_shell_large '["1/1"]' "non-shell files do not trigger 4-way shell sharding" 4
run_case extensionless_large '["1/4","2/4","3/4","4/4"]' "extensionless shell scripts count toward shard threshold" 4

test_harness::report
