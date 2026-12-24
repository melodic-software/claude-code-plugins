#!/usr/bin/env bash
# test-scope: scripts/check-skill-size-ratchets.sh scripts/check-spoke-heading-cites.sh
set -uo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)" || exit 2
# shellcheck source=test-harness.sh
. "$SCRIPTS_DIR/lib/test-harness.sh" || exit 2

real_python="$(python3 -I -c 'import sys; sys.stdout.write(sys.executable)')" || exit 2
tmp="$(mktemp -d)" || exit 2
trap 'rm -rf "$tmp"' EXIT

fixture_repo() {
  local root="$1"
  mkdir -p "$root/scripts/lib"
  cp "$SCRIPTS_DIR/lib/python-probe.sh" "$root/scripts/lib/"
  cp "$SCRIPTS_DIR/check-skill-size-ratchets.sh" "$SCRIPTS_DIR/check-spoke-heading-cites.sh" "$root/scripts/"
}

stub_path() {
  local tool
  mkdir -p "$1"
  for tool in cat dirname sed tr; do
    ln -s "$(command -v "$tool")" "$1/$tool"
  done
}

stub_python() {
  local file="$1" version="$2"
  cat >"$file" <<EOF
#!/bin/sh
[ "\$1" = -I ] && shift
if [ "\$1" = -c ]; then
  exec "$real_python" -I -c 'import sys; sys.version_info = ($version, 0); exec(sys.argv[1])' "\$2"
fi
echo "ran \${0##*/} \${1##*/} \$2"
EOF
  chmod +x "$file"
}

expect() {
  local name="$1" root="$2" path="$3" want_rc="$4" out rc want
  shift 4
  out="$(PATH="$path" "$BASH" "$root/scripts/$gate.sh" --check 2>&1)"
  rc=$?
  for want in "$@"; do
    if ((rc != want_rc)) || [[ "$out" != *"$want"* ]]; then
      bad "$name" "want exit $want_rc and '$want'; got exit $rc: $out"
      return
    fi
  done
  ok "$name"
}

fixture_repo "$tmp/repo"
printf '%s\n' '[project]' 'requires-python = ">=3.7"' >"$tmp/repo/pyproject.toml"
fixture_repo "$tmp/no-pyproject"

for name in none broken old floor second; do
  stub_path "$tmp/$name"
done
printf '%s\n' '#!/bin/sh' 'exit 1' >"$tmp/broken/python3"
chmod +x "$tmp/broken/python3"
stub_python "$tmp/old/python3" "3, 6"
stub_python "$tmp/floor/python3" "3, 7"
stub_python "$tmp/second/python3" "3, 6"
stub_python "$tmp/second/python" "3, 7"

for gate in check-skill-size-ratchets check-spoke-heading-cites; do
  expect "$gate exits 2 on an older python3 and names both versions" "$tmp/repo" "$tmp/old" 2 \
    "$gate: python3 is Python 3.6. This check needs Python 3.7 or later" "Fix: " "Not a fix: "
  for name in none broken; do
    expect "$gate exits 2 when no Python runs ($name)" "$tmp/repo" "$tmp/$name" 2 \
      "$gate: no python3 or python on PATH runs. This check needs Python 3.7 or later"
  done
  expect "$gate runs on the oldest supported python3" "$tmp/repo" "$tmp/floor" 0 "ran python3 $gate.py --check"
  expect "$gate skips an older python3 for a newer python" "$tmp/repo" "$tmp/second" 0 "ran python $gate.py --check"
  expect "$gate names the file when it cannot read the version" "$tmp/no-pyproject" "$tmp/floor" 2 \
    "$gate: cannot read requires-python in pyproject.toml. Fix: "
done

test_harness::report
