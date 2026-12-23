#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scope-resolve.sh
source "$SCRIPT_DIR/scope-resolve.sh"

FAILED=0
pass() { printf 'PASS: %s\n' "$1"; }
fail() {
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n  %s\n' "$1" "$2" >&2
}

scope_without_ghq() { SCOPE_CWD="$1" REPO_FLEET_GHQ_BIN=/nonexistent scope_resolve_fallback; }
expect_scope() {
  local label="$1" cwd="$2" want="$3" out
  out="$(scope_without_ghq "$cwd")"
  if [[ "$out" == "$want" ]]; then pass "$label"; else fail "$label" "$out"; fi
}
expect_no_scope() {
  local label="$1" cwd="$2" out code
  out="$(scope_without_ghq "$cwd")"
  code=$?
  if [[ "$code" -eq 3 && -z "$out" ]]; then pass "$label"; else fail "$label" "code=$code out=$out"; fi
}

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/deep/1/2/3/empty" "$TMP/named"
EMPTY="$TMP/deep/1/2/3/empty"
SOLO="$TMP/iso/a/b/c/repo"
mkdir -p "$SOLO"
git -C "$SOLO" init -q -b main

expect_no_scope "no rung exits 3" "$EMPTY"

out="$(SCOPE_CWD="$EMPTY" REPO_FLEET_GHQ_BIN=/nonexistent scope_resolve_fallback "$TMP/named")"
if [[ "$?" -eq 0 && "$out" == *"repo"*"$TMP/named"* && "$out" == *provenance$'\t'named* ]]; then
  pass "named path wins"
else
  fail "named path wins" "$out"
fi

cat >"$TMP/ghq" <<EOF
#!/bin/sh
printf '%s\n' "\$*" >"$TMP/ghq-args"
[ "\$*" = "root --all" ] || exit 1
printf '%s\n' '$TMP/ghq-root' '$TMP/ghq-root2'
EOF
mkdir -p "$TMP/ghq-root" "$TMP/ghq-root2"
chmod +x "$TMP/ghq"
out="$(SCOPE_CWD="$EMPTY" REPO_FLEET_GHQ_BIN="$TMP/ghq" scope_resolve_fallback)"
if [[ "$out" == *"root"$'\t'"$TMP/ghq-root"$'\n'* && "$out" == *"root"$'\t'"$TMP/ghq-root2"* &&
  "$out" == *provenance$'\t'ghq* && "$(cat "$TMP/ghq-args")" == "root --all" ]]; then
  pass "ghq root --all is the next rung and every root is emitted"
else
  fail "ghq root is the next rung" "$out"
fi

expect_scope "cwd git checkout is the rung when no ancestor holds 2 repos" "$SOLO" "repo"$'\t'"$SOLO"$'\n'"provenance"$'\t'"cwd"

mkdir -p "$SOLO/src/x"
expect_scope "a subdirectory of a checkout resolves the checkout top" "$SOLO/src/x" "repo"$'\t'"$SOLO"$'\n'"provenance"$'\t'"cwd"

mkfleet() {
  local i
  for ((i = 1; i <= $2; i++)); do git -C "$1" init -q -b main "$1/r$i"; done
}
mkdir -p "$TMP/a2/work" "$TMP/a1/w1/w2/w3/work" "$TMP/a5/x1/x2/x3/x4/x5"
mkfleet "$TMP/a2" 2
mkfleet "$TMP/a1" 1
mkfleet "$TMP/a5" 2

expect_scope "parent holding 2 repos is emitted as ancestor" "$TMP/a2/work" "root"$'\t'"$TMP/a2"$'\n'"provenance"$'\t'"ancestor"

mkdir -p "$TMP/fleet"
git -C "$TMP/fleet" init -q -b main "$TMP/fleet/one"
git -C "$TMP/fleet" init -q -b main "$TMP/fleet/two"
git -C "$TMP/fleet" init -q -b main "$TMP/fleet/three"
want="root"$'\t'"$TMP/fleet"$'\n'"provenance"$'\t'"ancestor"
expect_scope "cwd at a checkout root resolves its sibling fleet as ancestor" "$TMP/fleet/one" "$want"

mkdir -p "$TMP/hidden"
git -C "$TMP/hidden" init -q -b main "$TMP/hidden/.one"
git -C "$TMP/hidden" init -q -b main "$TMP/hidden/.two"
expect_scope "dot-prefixed sibling checkouts qualify a parent as the ancestor" "$TMP/hidden/.one" "root"$'\t'"$TMP/hidden"$'\n'"provenance"$'\t'"ancestor"

mkdir -p "$TMP/fleet/one/a/b/c/d"
expect_scope "the ancestor probe counts from the checkout top, not the working directory" "$TMP/fleet/one/a/b/c/d" "$want"

expect_no_scope "parent holding 1 repo is not emitted" "$TMP/a1/w1/w2/w3/work"

expect_no_scope "ancestor 5 levels up is not found" "$TMP/a5/x1/x2/x3/x4/x5"

if [[ "$FAILED" -eq 0 ]]; then
  printf 'OK\n'
  exit 0
fi
exit 1
