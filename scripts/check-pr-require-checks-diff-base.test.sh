#!/usr/bin/env bash
# test-scope: scripts/check-pr-require-checks-diff-base.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
SCRIPT="$SELF_DIR/check-pr-require-checks-diff-base.sh"

# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh" || exit 2
# shellcheck source=lib/fixture-tree.sh
. "$SELF_DIR/lib/fixture-tree.sh" || exit 2

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

seed_fixture() {
  local dir="$1"
  mkdir -p "$dir/.github/workflows" "$dir/.github/scripts/pr-require-checks" "$dir/scripts"
  cat >"$dir/.github/workflows/pr-require-checks.yml" <<'YAML'
name: PR Require Checks
jobs:
  select-tests:
    steps:
      - name: Resolve the diff base
        id: base
        uses: melodic-software/ci-workflows/.github/actions/resolve-diff-base@main
        env:
          BASE_REF: ${{ github.base_ref }}
          MERGE_GROUP_BASE_SHA: ${{ github.event.merge_group.base_sha }}
  lint-repo:
    steps:
      - name: Run gate
        env:
          DIFF_BASE: ${{ needs.select-tests.outputs.lane_base }}
        run: scripts/some-gate.sh "$DIFF_BASE"
YAML
}

expect() {
  local label="$1" want_rc="$2" dir="$3" out rc needle found=1
  shift 3
  out="$(bash "$SCRIPT" --check --root "$dir" 2>&1)" && rc=0 || rc=$?
  for needle in "$@"; do
    [[ "$out" == *"$needle"* ]] || found=0
  done
  if [[ "$rc" -eq "$want_rc" && "$found" -eq 1 ]]; then
    ok "$label"
  else
    bad "$label" "rc=$rc out=$out"
  fi
}

f_clean="$TMP/clean"
seed_fixture "$f_clean"
cat >"$f_clean/scripts/run-sample-hygiene.sh" <<'SH'
#!/usr/bin/env bash
scripts/some-check.sh "${DIFF_BASE:-}"
SH
cat >"$f_clean/.github/scripts/pr-require-checks/sample-gate.sh" <<'SH'
#!/usr/bin/env bash
"$@" "${DIFF_BASE:-}"
SH
expect "fixture with only resolver BASE_REF and DIFF_BASE helpers passes" 0 "$f_clean"

f_direct="$TMP/direct"
seed_fixture "$f_direct"
cat >>"$f_direct/.github/workflows/pr-require-checks.yml" <<'YAML'
      - name: Bad direct ref
        env:
          BASE_REF: ${{ github.base_ref }}
        run: scripts/other.sh "origin/$BASE_REF"
YAML
expect "rejects direct origin/\$BASE_REF and non-resolver BASE_REF in workflow" 1 "$f_direct" \
  "origin/\$BASE_REF" \
  "BASE_REF env binding outside resolve-diff-base action"

f_expr="$TMP/expr"
seed_fixture "$f_expr"
cat >>"$f_expr/.github/workflows/pr-require-checks.yml" <<'YAML'
      - name: Bad expr ref
        env:
          VALIDATE_CONTRACTS_BASE_REF: origin/${{ github.base_ref || 'main' }}
        run: scripts/other.sh
YAML
expect "rejects direct origin/\${{ github.base_ref }} expression in workflow" 1 "$f_expr" \
  "origin/\${{ github.base_ref }}"

f_helper="$TMP/helper"
seed_fixture "$f_helper"
cat >"$f_helper/scripts/run-sample-hygiene.sh" <<'SH'
#!/usr/bin/env bash
scripts/some-check.sh "origin/${BASE_REF:?BASE_REF is required}"
SH
expect "rejects direct origin/\${BASE_REF} in hygiene helper script" 1 "$f_helper" \
  "scripts/run-sample-hygiene.sh:2:"

f_pr_helper="$TMP/pr-helper"
seed_fixture "$f_pr_helper"
cat >"$f_pr_helper/.github/scripts/pr-require-checks/sample-gate.sh" <<'SH'
#!/usr/bin/env bash
"$@" "origin/$base_ref"
SH
expect "rejects direct origin/\$base_ref in .github/scripts/pr-require-checks helper" 1 "$f_pr_helper" \
  ".github/scripts/pr-require-checks/sample-gate.sh:2:"

f_action_clean="$TMP/action-clean"
seed_fixture "$f_action_clean"
mkdir -p "$f_action_clean/.github/actions/pr-require-checks/select-tests"
cat >"$f_action_clean/.github/actions/pr-require-checks/select-tests/action.yml" <<'YAML'
name: Select Tests
runs:
  using: composite
  steps:
  - name: Resolve the diff base
    id: base
    uses: melodic-software/ci-workflows/.github/actions/resolve-diff-base@main
    env:
      BASE_REF: ${{ github.base_ref }}
  - name: Run gate
    env:
      DIFF_BASE: ${{ steps.base.outputs.ref }}
    shell: bash
    run: scripts/some-gate.sh "$DIFF_BASE"
YAML
expect "allows resolver BASE_REF in 2-space composite action" 0 "$f_action_clean"

f_action_bad="$TMP/action-bad"
seed_fixture "$f_action_bad"
mkdir -p "$f_action_bad/.github/actions/pr-require-checks/lint-repo"
cat >"$f_action_bad/.github/actions/pr-require-checks/lint-repo/action.yml" <<'YAML'
name: Lint Repo
runs:
  using: composite
  steps:
  - name: Bad composite step
    env:
      BASE_REF: ${{ github.base_ref }}
    shell: bash
    run: scripts/some-gate.sh
YAML
expect "rejects non-resolver BASE_REF in 2-space composite action" 1 "$f_action_bad" \
  ".github/actions/pr-require-checks/lint-repo/action.yml:7: BASE_REF env binding outside resolve-diff-base action"

out="$(bash "$SCRIPT" --bogus 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 2 ]]; then
  ok "unknown option exits 2"
else
  bad "unknown option exits 2" "rc=$rc out=$out"
fi

partial=""
fixture_tree::build partial --sut "$SCRIPT"
rm "$partial/scripts/lib/diff-base-scan.awk"
out="$(bash "$partial/scripts/check-pr-require-checks-diff-base.sh" --check --root "$f_direct" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 2 && "$out" == *"diff-base-scan.awk failed on .github/workflows/pr-require-checks.yml"* ]]; then
  ok "a scan that cannot read its program exits 2"
else
  bad "a scan that cannot read its program exits 2" "rc=$rc out=$out"
fi

test_harness::report
