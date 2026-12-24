#!/usr/bin/env bash
# test-scope: pyproject.toml scripts/check-skill-size-ratchets.sh scripts/check-spoke-heading-cites.sh
set -uo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)" || exit 2
# shellcheck source=test-harness.sh
. "$SCRIPTS_DIR/lib/test-harness.sh" || exit 2

real_python="$(command -v python3)" || exit 2
tmp="$(mktemp -d)" || exit 2
trap 'rm -rf "$tmp"' EXIT

stub_python3() {
  local dir="$1" version="$2"
  mkdir -p "$dir"
  cat >"$dir/python3" <<EOF
#!/usr/bin/env bash
if [[ "\$1 \$2" == "-I -c" ]]; then
  exec "$real_python" -I -c 'import sys; sys.version_info = ($version, 0); exec(sys.argv[1])' "\$3"
fi
echo "ran \${2##*/} \$3"
EOF
  chmod +x "$dir/python3"
}

expect() {
  local name="$1" dir="$2" gate="$3" want_rc="$4" out rc want
  shift 4
  out="$(PATH="$dir:$PATH" "$BASH" "$SCRIPTS_DIR/$gate.sh" --check 2>&1)"
  rc=$?
  for want in "$@"; do
    if ((rc != want_rc)) || [[ "$out" != *"$want"* ]]; then
      bad "$name" "want exit $want_rc and '$want'; got exit $rc: $out"
      return
    fi
  done
  ok "$name"
}

stub_python3 "$tmp/old" "3, 11"
stub_python3 "$tmp/floor" "3, 12"
mkdir "$tmp/broken"
printf '%s\n' '#!/bin/sh' 'exit 1' >"$tmp/broken/python3"
chmod +x "$tmp/broken/python3"

for gate in check-skill-size-ratchets check-spoke-heading-cites; do
  expect "$gate exits 2 on an older python3 and names both versions" "$tmp/old" "$gate" 2 \
    "$gate: python3 is Python 3.11" "3.12 or later" "Fix: " "Not a fix: "
  expect "$gate exits 2 on a python3 that does not run" "$tmp/broken" "$gate" 2 \
    "$gate: python3 does not run" "3.12 or later"
  expect "$gate runs on the oldest supported python3" "$tmp/floor" "$gate" 0 "ran $gate.py --check"
done

test_harness::report
