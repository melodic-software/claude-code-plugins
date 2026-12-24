#!/usr/bin/env bash
# test-scope: scripts/*.sh
# shellcheck disable=SC2016  # child programs stay single-quoted so this shell does not expand $1 before bash -c
set -uo pipefail

TMP_ROOT="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP_ROOT"' EXIT

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SELF_DIR/../.." && pwd)"
# shellcheck source=changed-files.sh
. "$SELF_DIR/changed-files.sh"
# shellcheck source=gate-entry.sh
. "$SELF_DIR/gate-entry.sh"
# shellcheck source=../test-git-helpers.sh
. "$SELF_DIR/../test-git-helpers.sh"
# shellcheck source=test-harness.sh
. "$SELF_DIR/test-harness.sh"

LIB="$SELF_DIR/gate-entry.sh"

child() {
  local script="$1"
  shift
  bash -c "$script" bash "$LIB" "$@"
}

expect_child() {
  local label="$1" want_rc="$2" want_out="$3" script="$4" rc=0 out
  out="$(child "$script" 2>&1)" || rc=$?
  if [[ "$rc" -eq "$want_rc" && ("$want_out" == - || "$out" == "$want_out") ]]; then
    ok "$label"
  else
    fail "$label: rc=$rc out=$out"
  fi
}

expect_child "finish maps 0 to 0" 0 - \
  'source "$1"; gate_entry::finish 0'
expect_child "finish maps 1 to 1" 1 - \
  'source "$1"; gate_entry::finish 1'
expect_child "finish maps any other status to 2" 2 - \
  'source "$1"; gate_entry::finish 9'
expect_child "finish with no status is fail-closed 2" 2 - \
  'source "$1"; gate_entry::finish'

expect_child "classify --all sets the all mode" 0 'all' \
  'source "$1"; gate_entry::classify --all; printf "%s" "$GE_MODE"'
expect_child "classify --paths keeps the file list and does not exit" 0 'paths a.sh b.sh' \
  'source "$1"; gate_entry::classify --paths a.sh b.sh; printf "%s %s" "$GE_MODE" "${GE_PATHS[*]}"'
expect_child "classify with no arguments returns 2" 2 - \
  'source "$1"; gate_entry::classify'
expect_child "classify --paths with no files returns 2" 2 - \
  'source "$1"; gate_entry::classify --paths'
expect_child "classify --all rejects extra arguments" 2 - \
  'source "$1"; gate_entry::classify --all extra'
expect_child "classify rejects an unknown flag" 2 - \
  'source "$1"; gate_entry::classify --nope'

log="$(mktemp "$TMP_ROOT/f.XXXXXX")"
rc=0
child 'source "$1"; git() { printf x >>"$2"; return 1; }; gate_entry::classify --all' "$log" || rc=$?
if [[ "$rc" -eq 0 && ! -s "$log" ]]; then
  ok "--all does not consult a ref"
else
  fail "--all consulted git or failed (rc=$rc log=$(cat "$log"))"
fi
: >"$log"
rc=0
child 'source "$1"; git() { printf x >>"$2"; return 1; }; gate_entry::classify --paths f.sh' "$log" || rc=$?
if [[ "$rc" -eq 0 && ! -s "$log" ]]; then
  ok "--paths does not consult a ref"
else
  fail "--paths consulted git or failed (rc=$rc log=$(cat "$log"))"
fi
rm -f "$log"

expect_child "a declared ref mode sets the flag and the ref" 0 '--check-bump HEAD' \
  'source "$1"; GE_FLAGS=(--check --check-bump:ref); gate_entry::classify --check-bump HEAD; printf "%s %s" "$GE_MODE" "$GE_REF"'
expect_child "a declared ref mode exits 2 with the gate's own diagnostic on a bad ref" 2 'gate: bad ref' \
  'source "$1"; GE_FLAGS=(--check-bump:ref); GE_BAD_REF_MSG="gate: bad ref"; gate_entry::classify --check-bump definitely-not-a-ref'
expect_child "a declared no-ref mode sets the flag and no ref" 0 '--check|' \
  'source "$1"; GE_FLAGS=(--check --check-bump:ref); gate_entry::classify --check; printf "%s|%s" "$GE_MODE" "$GE_REF"'
expect_child "a declared no-ref mode rejects extra arguments" 2 - \
  'source "$1"; GE_FLAGS=(--check); gate_entry::classify --check extra'
expect_child "an undeclared flag returns 2 without printing" 2 '' \
  'source "$1"; GE_FLAGS=(--check); gate_entry::classify --check-bump HEAD'
expect_child "declared flags replace the legacy modes" 2 '' \
  'source "$1"; GE_FLAGS=(--check); gate_entry::classify --all || gate_entry::classify HEAD'
expect_child "a declared ref mode with no ref returns 2 without printing" 2 '' \
  'source "$1"; GE_FLAGS=(--check-bump:ref); gate_entry::classify --check-bump'
expect_child "a declared ref mode rejects extra arguments" 2 - \
  'source "$1"; GE_FLAGS=(--check-bump:ref); gate_entry::classify --check-bump HEAD extra'
expect_child "a gate that declares nothing still rejects a flag" 2 '' \
  'source "$1"; gate_entry::classify --check'
expect_child "classify of a resolvable base ref still sets the base mode" 0 'base HEAD' \
  'source "$1"; gate_entry::classify HEAD; printf "%s %s" "$GE_MODE" "$GE_REF"'

rc=0
out="$(child 'source "$1"; gate_entry::require_base definitely-not-a-ref' 2>&1)" || rc=$?
if [[ "$rc" -eq 2 && "$out" == *"not a valid commit"* ]]; then
  ok "an unresolvable base ref exits 2 from the parent shell"
else
  fail "parent require_base rc=$rc out=$out"
fi

rc=0
out="$(child 'source "$1"; mapfile -t files < <(gate_entry::require_base definitely-not-a-ref); echo SWALLOWED; exit 0' 2>&1)" || rc=$?
if [[ "$rc" -eq 2 && "$out" != *SWALLOWED* ]]; then
  ok "mapfile cannot swallow an unresolvable base ref"
else
  fail "mapfile swallow rc=$rc out=$out"
fi

rc=0
out="$(child 'source "$1"; files="$(gate_entry::require_base definitely-not-a-ref)"; echo SWALLOWED; exit 0' 2>&1)" || rc=$?
if [[ "$rc" -eq 2 && "$out" != *SWALLOWED* ]]; then
  ok "command substitution cannot swallow an unresolvable base ref"
else
  fail "command-substitution swallow rc=$rc out=$out"
fi

rc=0
out="$(child 'source "$1"; gate_entry::classify definitely-not-a-ref' 2>&1)" || rc=$?
if [[ "$rc" -eq 2 && "$out" == *"not a valid commit"* ]]; then
  ok "classify of an unresolvable base ref exits 2"
else
  fail "classify bad ref rc=$rc out=$out"
fi

repo="$(mktemp -d "$TMP_ROOT/d.XXXXXX")" || exit 2
git_init_test_repo "$repo" >/dev/null
printf 'seed\n' >"$repo/f.txt"
git_test_config "$repo" add -A >/dev/null
git_test_config "$repo" commit -qm base >/dev/null

paths=()
if (
  cd "$repo" || exit 1
  gate_entry::collect_changed paths HEAD --
  [[ ${#paths[@]} -eq 0 ]]
); then
  ok "a clean diff is an empty discovery, not a failure"
else
  fail "empty discovery was not reported"
fi

printf 'changed\n' >"$repo/f.txt"
paths=()
if (
  cd "$repo" || exit 1
  gate_entry::collect_changed paths HEAD --
  [[ ${#paths[@]} -eq 1 && "${paths[0]}" == "f.txt" ]]
); then
  ok "a real change is a populated discovery"
else
  fail "populated discovery returned the wrong paths"
fi

base="$(git -C "$repo" rev-parse HEAD)"
subtree="$(git -C "$repo" rev-parse "HEAD^{tree}")"
rm -f "$repo/.git/objects/${subtree:0:2}/${subtree:2}"
rc=0
out="$(child 'source "$1"; cd "$2" || exit 1; gate_entry::collect_changed paths "$3" --; echo SWALLOWED; exit 0' "$repo" "$base" 2>&1)" || rc=$?
if [[ "$rc" -eq 2 && "$out" != *SWALLOWED* && "$out" == *"refusing to report an empty change set"* ]]; then
  ok "a failed diff exits 2 instead of an empty discovery"
else
  fail "failed diff rc=$rc out=$out"
fi
rm -rf "$repo"

BASE_REF_ALLOW=(
  'check-silent-revert.sh|sha="$(git rev-parse --verify "${commit}^{commit}"|captures the resolved sha'
  'check-silent-revert.sh|git rev-parse --verify "${sha}^1"|captures the first parent'
  'check-silent-revert.sh|git rev-parse --verify "${parent}:${file}"|captures a blob id'
  'check-silent-revert.sh|git rev-parse --verify "${commit}:${file}"|captures a blob id'
  'check-stale-base-overlap.sh|base_tip="$(git rev-parse "${base_ref}^{commit}")"|captures the resolved sha'
  'check-affected.sh|base="$(git rev-parse --verify --quiet "$base^{commit}")"|captures the resolved sha'
  "check-changelog-parity.sh|git rev-parse -q --verify 'HEAD^2'|probes for a merge commit, not a base ref"
  "check-changelog-fragments.sh|git rev-parse -q --verify 'HEAD^2'|probes for a merge commit, not a base ref"
  "changelog-fragments.sh|git rev-parse -q --verify 'HEAD^2'|probes for a merge commit, not a base ref"
)

base_ref_predicate_hits() {
  local dir="$1" hit name line entry sub allowed
  local pattern="rev-parse.*(\\^\\{commit\\}|--ver""ify)"
  while IFS= read -r hit; do
    line="${hit#*:}"
    name="${hit%%:*}"
    name="${name##*/}"
    [[ "$name" == changed-files.sh || "$name" == gate-entry.test.sh ]] && continue
    [[ "${line#*:}" =~ ^[[:space:]]*# ]] && continue
    allowed=0
    for entry in "${BASE_REF_ALLOW[@]}"; do
      sub="${entry#*|}"
      [[ "${entry%%|*}" == "$name" && "$line" == *"${sub%%|*}"* ]] && allowed=1
    done
    ((allowed)) || printf '%s:%s\n' "$name" "$line"
  done < <(cd "$dir" && grep -HnE "$pattern" ./*.sh ./lib/*.sh 2>/dev/null || true)
}

stale_base_ref_allow() {
  local dir="$1" entry file sub
  for entry in "${BASE_REF_ALLOW[@]}"; do
    file="${entry%%|*}"
    sub="${entry#*|}"
    grep -qF -- "${sub%%|*}" "$dir/$file" "$dir/lib/$file" 2>/dev/null || printf '%s\n' "$entry"
  done
}

hits="$(base_ref_predicate_hits "$REPO_ROOT/scripts")"
if [[ -z "$hits" ]]; then
  ok "no script hand-rolls the base-ref predicate"
else
  fail "hand-rolled base-ref predicate still present: $hits"
fi

stale="$(stale_base_ref_allow "$REPO_ROOT/scripts")"
if [[ -z "$stale" ]]; then
  ok "every base-ref allowlist entry still matches a line"
else
  fail "stale base-ref allowlist entries: $stale"
fi

scratch="$(mktemp -d "$TMP_ROOT/d.XXXXXX")" || exit 2
printf '%s\n' 'git rev-parse -q --verify "$b^{commit}" >/dev/null || exit 2' >"$scratch/scratch.sh"
if [[ -n "$(base_ref_predicate_hits "$scratch")" ]]; then
  ok "a scratch script hand-rolling the predicate is caught"
else
  fail "the guard missed a hand-rolled predicate"
fi
if [[ -n "$(stale_base_ref_allow "$scratch")" ]]; then
  ok "an allowlist entry matching no line is reported stale"
else
  fail "the stale allowlist check passed against a tree with none of the entries"
fi
rm -rf "$scratch"

test_harness::report
