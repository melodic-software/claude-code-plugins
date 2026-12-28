#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/select-changed-shell.sh scripts/lib/shell-portability-scope.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/select-changed-shell.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/repo/scripts"
cat >"$TMP/repo/scripts/select-shell-lint-files.sh" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$1" >"$TMP/arg.txt"
if [[ "\${FAIL_SELECT:-0}" == "1" ]]; then
  exit 1
fi
printf 'scripts/a.sh\nscripts/b.sh\n'
EOF
chmod +x "$TMP/repo/scripts/select-shell-lint-files.sh"

: >"$TMP/out"
(
  cd "$TMP/repo" || exit 1
  DIFF_BASE="abc" RUNNER_TEMP="$TMP" GITHUB_OUTPUT="$TMP/out" bash "$SCRIPT"
)
rc=$?
list="$(sed -n 's/^files-from=//p' "$TMP/out")"
if [[ "$rc" -eq 0 && "$(cat "$TMP/arg.txt")" == "abc" && -f "$list" && "$(cat "$list")" == $'scripts/a.sh\nscripts/b.sh' ]]; then
  ok "writes the selection to a file and outputs only its path"
else
  bad "writes the selection to a file and outputs only its path" "rc=$rc out=$(cat "$TMP/out")"
fi

: >"$TMP/out"
(
  cd "$TMP/repo" || exit 1
  FAIL_SELECT=1 DIFF_BASE="abc" RUNNER_TEMP="$TMP" GITHUB_OUTPUT="$TMP/out" bash "$SCRIPT"
)
rc=$?
if [[ "$rc" -eq 0 && "$(cat "$TMP/out")" == 'files-from=' ]]; then
  ok "outputs no list, so the whole tree is linted, when select-shell-lint-files.sh fails"
else
  bad "outputs no list, so the whole tree is linted, when select-shell-lint-files.sh fails" "rc=$rc out=$(cat "$TMP/out")"
fi

mkdir -p "$TMP/assembled/scripts/lib" "$TMP/assembled/plugins/demo" "$TMP/assembled/.dist/test-root/plugins/demo"
cp "$ROOT/scripts/lib/shell-portability-scope.sh" "$TMP/assembled/scripts/lib/"
cat >"$TMP/assembled/scripts/ensure-assembled-plugins.sh" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in
  --should-use) exit 0 ;;
  --print-root) printf '%s\n' ".dist/test-root" ;;
  --all) exit 0 ;;
  *) exit 2 ;;
esac
EOF
chmod +x "$TMP/assembled/scripts/ensure-assembled-plugins.sh"
printf '#!/usr/bin/env bash\necho ok\n' >"$TMP/assembled/plugins/demo/run.sh"
printf '#!/usr/bin/env bash\necho ok\n' >"$TMP/assembled/.dist/test-root/plugins/demo/run.sh"
printf '#!/usr/bin/env bash\necho tool\n' >"$TMP/assembled/scripts/extless-tool"
cat >"$TMP/assembled/scripts/select-shell-lint-files.sh" <<'EOF'
#!/usr/bin/env bash
if [[ "${WHOLE_TREE:-0}" == "1" ]]; then
  exit 0
fi
printf 'plugins/demo/run.sh\nscripts/extless-tool\n'
EOF
chmod +x "$TMP/assembled/scripts/select-shell-lint-files.sh"
(
  unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  git init -q -b main "$TMP/assembled"
  git -C "$TMP/assembled" add scripts plugins
  git -C "$TMP/assembled" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -q -m init --no-verify
)

: >"$TMP/out"
: >"$TMP/env"
(
  cd "$TMP/assembled" || exit 1
  DIFF_BASE="abc" RUNNER_TEMP="$TMP" GITHUB_OUTPUT="$TMP/out" GITHUB_ENV="$TMP/env" bash "$SCRIPT"
)
rc=$?
list="$(sed -n 's/^files-from=//p' "$TMP/out")"
if [[ "$rc" -eq 0 && -f "$list" ]] &&
  grep -qxF '.dist/test-root/plugins/demo/run.sh' "$list" &&
  grep -qxF 'scripts/extless-tool' "$list" &&
  grep -qF -- '-P .dist/test-root' "$TMP/env"; then
  ok "assembled mode remaps plugins/* to .dist/test-root, keeps non-plugin paths, and exports SHELLCHECK_OPTS -P"
else
  bad "assembled mode remap" "rc=$rc list=$(cat "$list" 2>/dev/null) env=$(cat "$TMP/env" 2>/dev/null)"
fi

: >"$TMP/out"
: >"$TMP/env"
(
  cd "$TMP/assembled" || exit 1
  WHOLE_TREE=1 DIFF_BASE="abc" RUNNER_TEMP="$TMP" GITHUB_OUTPUT="$TMP/out" GITHUB_ENV="$TMP/env" bash "$SCRIPT"
)
rc=$?
list="$(sed -n 's/^files-from=//p' "$TMP/out")"
if [[ "$rc" -eq 0 && -f "$list" ]] &&
  grep -qxF '.dist/test-root/plugins/demo/run.sh' "$list" &&
  grep -qxF 'scripts/extless-tool' "$list"; then
  ok "assembled whole-tree fallback expands all tracked shell and extensionless scripts"
else
  bad "assembled whole-tree fallback" "rc=$rc list=$(cat "$list" 2>/dev/null)"
fi

mkdir -p "$TMP/sharded/scripts/lib"
cp "$ROOT/scripts/lib/shell-portability-scope.sh" "$TMP/sharded/scripts/lib/"
for n in 1 2 3 4 5 6; do
  printf '#!/usr/bin/env bash\necho %s\n' "$n" >"$TMP/sharded/scripts/s${n}.sh"
done
heavy=scripts/heavy.sh
{
  printf '#!/usr/bin/env bash\n'
  yes 'echo heavy' | head -n 50
} >"$TMP/sharded/$heavy"
cat >"$TMP/sharded/scripts/select-shell-lint-files.sh" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
chmod +x "$TMP/sharded/scripts/select-shell-lint-files.sh"
(
  unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  git init -q -b main "$TMP/sharded"
  git -C "$TMP/sharded" add scripts
  git -C "$TMP/sharded" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -q -m init --no-verify
)

: >"$TMP/union.txt"
shard_counts_ok=1
heavy_shard=""
for idx in 1 2 3 4; do
  mkdir -p "$TMP/shard-run-$idx"
  : >"$TMP/shard-out-$idx"
  (
    cd "$TMP/sharded" || exit 1
    SHELL_SHARD="$idx/4" DIFF_BASE="" RUNNER_TEMP="$TMP/shard-run-$idx" GITHUB_OUTPUT="$TMP/shard-out-$idx" bash "$SCRIPT"
  )
  rc=$?
  slist="$(sed -n 's/^files-from=//p' "$TMP/shard-out-$idx")"
  if [[ "$rc" -ne 0 || ! -s "$slist" ]]; then
    shard_counts_ok=0
  else
    cat "$slist" >>"$TMP/union.txt"
    grep -qxF "$heavy" "$slist" && heavy_shard="$(cat "$slist")"
  fi
done
expected_total=$(git -C "$TMP/sharded" ls-files -- '*.sh' | wc -l)
union_total=$(wc -l <"$TMP/union.txt")
union_unique=$(LC_ALL=C sort -u "$TMP/union.txt" | wc -l)
if [[ "$shard_counts_ok" -eq 1 && "$union_total" -eq "$expected_total" && "$union_unique" -eq "$expected_total" ]]; then
  ok "SHELL_SHARD partitions whole-tree shell corpus disjointly across 4 shards"
else
  bad "SHELL_SHARD 4-way partition" "ok=$shard_counts_ok expected=$expected_total total=$union_total unique=$union_unique"
fi

if [[ "$heavy_shard" == "$heavy" ]]; then
  ok "a script with more lines than the rest together gets a shard of its own"
else
  bad "a script with more lines than the rest together gets a shard of its own" "shard=$heavy_shard"
fi

: >"$TMP/bad-shard-out"
(
  cd "$TMP/sharded" || exit 1
  SHELL_SHARD="5/4" RUNNER_TEMP="$TMP" GITHUB_OUTPUT="$TMP/bad-shard-out" bash "$SCRIPT" 2>/dev/null
)
rc=$?
if [[ "$rc" -eq 2 ]]; then
  ok "invalid SHELL_SHARD fails closed with exit 2"
else
  bad "invalid SHELL_SHARD fails closed" "rc=$rc"
fi

test_harness::report
