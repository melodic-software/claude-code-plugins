#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/install-ci-requirements.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/install-ci-requirements.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/bin" "$TMP/repo/.github" "$TMP/rt"
cat >"$TMP/repo/.github/requirements-ci.txt" <<'EOF'
pyyaml==6.0.2 \
    --hash=sha256:aaa
tree-sitter==0.24.0 \
    --hash=sha256:bbb
tree-sitter-python==0.23.6 \
    --hash=sha256:ccc
ruff==0.15.0
EOF

cat >"$TMP/bin/python" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >>"$TMP/calls.log"
if [[ "\${FAIL_PIP:-0}" == "1" ]]; then
  exit 1
fi
EOF
cat >"$TMP/bin/pyright" <<'EOF'
#!/usr/bin/env bash
echo "pyright 1.1.414"
EOF
cat >"$TMP/bin/vulture" <<'EOF'
#!/usr/bin/env bash
echo "vulture 2.14"
EOF
chmod +x "$TMP/bin/python" "$TMP/bin/pyright" "$TMP/bin/vulture"

(
  cd "$TMP/repo" || exit 1
  : >"$TMP/calls.log"
  PATH="$TMP/bin:$PATH" bash "$SCRIPT"
)
rc=$?
if [[ "$rc" -eq 0 ]] && grep -qxF -- '-m pip install --only-binary=:all: --require-hashes --requirement .github/requirements-ci.txt' "$TMP/calls.log"; then
  ok "default mode installs pinned CI requirements with hashes"
else
  bad "default mode installs pinned CI requirements with hashes" "rc=$rc calls=$(cat "$TMP/calls.log")"
fi

out="$(
  cd "$TMP/repo" || exit 1
  : >"$TMP/calls.log"
  PATH="$TMP/bin:$PATH" bash "$SCRIPT" --with-pyright 2>&1
)"
rc=$?
if [[ "$rc" -eq 0 ]] &&
  grep -qxF -- '-m pip install --only-binary=:all: --require-hashes --requirement .github/requirements-pyright.txt' "$TMP/calls.log" &&
  grep -qF 'pyright 1.1.414' <<<"$out" &&
  grep -qF 'vulture 2.14' <<<"$out"; then
  ok "--with-pyright installs the locked Pyright with hashes and logs tool versions"
else
  bad "--with-pyright installs the locked Pyright with hashes and logs tool versions" "rc=$rc out=$out"
fi

(
  cd "$TMP/repo" || exit 1
  : >"$TMP/calls.log"
  PATH="$TMP/bin:$PATH" RUNNER_TEMP="$TMP/rt" bash "$SCRIPT" --tree-sitter
)
rc=$?
if [[ "$rc" -eq 0 ]] &&
  grep -qF 'tree-sitter==0.24.0' "$TMP/rt/tree-sitter.txt" &&
  grep -qF 'tree-sitter-python==0.23.6' "$TMP/rt/tree-sitter.txt" &&
  ! grep -qF 'pyyaml' "$TMP/rt/tree-sitter.txt"; then
  ok "--tree-sitter extracts only tree-sitter pinned packages and their hashes"
else
  bad "--tree-sitter extracts only tree-sitter pinned packages and their hashes" "rc=$rc txt=$(cat "$TMP/rt/tree-sitter.txt")"
fi

out="$(
  cd "$TMP/repo" || exit 1
  PATH="$TMP/bin:$PATH" FAIL_PIP=1 RUNNER_TEMP="$TMP/rt" bash "$SCRIPT" --tree-sitter 2>&1
)"
rc=$?
if [[ "$rc" -eq 0 && "$out" == *"::warning::tree-sitter did not install"* ]]; then
  ok "--tree-sitter degrades to a warning when pip fails"
else
  bad "--tree-sitter degrades to a warning when pip fails" "rc=$rc out=$out"
fi

(
  cd "$TMP/repo" || exit 1
  PATH="$TMP/bin:$PATH" FAIL_PIP=1 bash "$SCRIPT" >/dev/null 2>&1
)
rc=$?
if [[ "$rc" -ne 0 ]]; then
  ok "default mode fails closed when pip fails"
else
  bad "default mode fails closed when pip fails" "rc=$rc"
fi

(
  cd "$TMP/repo" || exit 1
  PATH="$TMP/bin:$PATH" bash "$SCRIPT" --bogus >/dev/null 2>&1
)
rc=$?
if [[ "$rc" -eq 2 ]]; then
  ok "unknown option exits 2"
else
  bad "unknown option exits 2" "rc=$rc"
fi

test_harness::report
