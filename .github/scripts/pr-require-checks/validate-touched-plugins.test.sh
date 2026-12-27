#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/validate-touched-plugins.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/validate-touched-plugins.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

init_repo() {
  local dir="$1"
  rm -rf "$dir"
  mkdir -p "$dir/scripts" "$dir/plugins/alpha" "$dir/plugins/beta"
  cat >"$dir/scripts/validate-plugins.sh" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\${VALIDATE_CONTRACTS_BASE_REF:-}" >"$TMP/contracts-base.txt"
if [[ "\$#" -eq 0 ]]; then
  printf 'FULL\n' >"$TMP/args.txt"
else
  printf '%s\n' "\$*" >"$TMP/args.txt"
fi
exit "\${FAIL_VAL:-0}"
EOF
  chmod +x "$dir/scripts/validate-plugins.sh"
  (
    cd "$dir" || exit 1
    git init -q -b main
    git config user.name test
    git config user.email test@example.com
    printf 'a\n' >plugins/alpha/a.txt
    printf 'b\n' >plugins/beta/b.txt
    git add .
    git commit -q -m init
    git rev-parse HEAD >"$TMP/base"
  )
}

init_repo "$TMP/r1"
(
  cd "$TMP/r1" || exit 1
  printf 'a2\n' >plugins/alpha/a.txt
  git add plugins/alpha/a.txt
  git commit -q -m alpha
  DIFF_BASE="$(cat "$TMP/base")" bash "$SCRIPT" scripts/validate-plugins.sh
)
rc=$?
if [[ "$rc" -eq 0 && "$(cat "$TMP/args.txt")" == "--only alpha " && "$(cat "$TMP/contracts-base.txt")" == "$(cat "$TMP/base")" ]]; then
  ok "narrows validation to touched plugins and exports VALIDATE_CONTRACTS_BASE_REF from DIFF_BASE"
else
  bad "narrows validation to touched plugins and exports VALIDATE_CONTRACTS_BASE_REF from DIFF_BASE" "rc=$rc args=$(cat "$TMP/args.txt") base=$(cat "$TMP/contracts-base.txt")"
fi

init_repo "$TMP/r2"
(
  cd "$TMP/r2" || exit 1
  mkdir -p .github/workflows
  printf 'x\n' >.github/workflows/pr-require-checks.yml
  printf 'a2\n' >plugins/alpha/a.txt
  git add .github/workflows/pr-require-checks.yml plugins/alpha/a.txt
  git commit -q -m wf
  DIFF_BASE="$(cat "$TMP/base")" bash "$SCRIPT" scripts/validate-plugins.sh
)
rc=$?
if [[ "$rc" -eq 0 ]] && grep -qxF 'FULL' "$TMP/args.txt"; then
  ok "runs full validation when pr-require-checks.yml changed"
else
  bad "runs full validation when pr-require-checks.yml changed" "rc=$rc args=$(cat "$TMP/args.txt")"
fi

(
  cd "$TMP/r1" || exit 1
  rm -f "$TMP/args.txt"
  DIFF_BASE="" bash "$SCRIPT" scripts/validate-plugins.sh
)
rc=$?
if [[ "$rc" -eq 0 ]] && grep -qxF 'FULL' "$TMP/args.txt" && [[ "$(cat "$TMP/contracts-base.txt")" == "origin/main" ]]; then
  ok "runs full validation and defaults VALIDATE_CONTRACTS_BASE_REF to origin/main when DIFF_BASE is empty"
else
  bad "runs full validation and defaults VALIDATE_CONTRACTS_BASE_REF to origin/main when DIFF_BASE is empty" "rc=$rc base=$(cat "$TMP/contracts-base.txt")"
fi

(
  cd "$TMP/r1" || exit 1
  FAIL_VAL=1 DIFF_BASE="" bash "$SCRIPT" scripts/validate-plugins.sh >/dev/null 2>&1
)
rc=$?
if [[ "$rc" -eq 1 ]]; then
  ok "propagates validator failure"
else
  bad "propagates validator failure" "rc=$rc"
fi

gate_files=("$ROOT"/scripts/plugin-mod-gate/*)
unlisted=''
for file in "${gate_files[@]}"; do
  case "$file" in
    *.test.*) ;;
    *) grep -qxF "  ${file#"$ROOT/"}" "$SCRIPT" || unlisted+="${file#"$ROOT/"} " ;;
  esac
done
if [[ -f "${gate_files[0]}" && -z "$unlisted" ]]; then
  ok "every mod gate file is a full-validation input"
else
  bad "every mod gate file is a full-validation input" "missing from full_inputs: ${unlisted:-the gate directory}"
fi

init_repo "$TMP/r3"
(
  cd "$TMP/r3" || exit 1
  mkdir -p scripts/plugin-mod-gate
  printf '{}\n' >scripts/plugin-mod-gate/mod-policy.json
  git add scripts/plugin-mod-gate/mod-policy.json
  git commit -q -m policy
  DIFF_BASE="$(cat "$TMP/base")" bash "$SCRIPT" scripts/validate-plugins.sh
)
rc=$?
if [[ "$rc" -eq 0 ]] && grep -qxF 'FULL' "$TMP/args.txt"; then
  ok "runs full validation when the mod policy changed"
else
  bad "runs full validation when the mod policy changed" "rc=$rc args=$(cat "$TMP/args.txt")"
fi

test_harness::report
