#!/usr/bin/env bash
# test-scope: scripts/shellcheck-scripts.sh scripts/plugin-bundles/shellcheck-sources.ts scripts/plugin-bundles/package.json
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh" || exit 2

if ! grep -q -- --rcfile <<<"$(shellcheck --help 2>&1)"; then
  echo "SKIP: no shellcheck with --rcfile here"
  exit 0
fi
work="$(mktemp -d)" || exit 2
trap 'rm -rf "$work"' EXIT
cd "$work" || exit 2

mkdir -p scripts lib plugins/alpha/hooks plugins/beta/hooks
printf 'external-sources=true\nsource-path=SCRIPTDIR\n' >rc
printf 'lib/a.sh plugins/alpha/lib/deep/a.sh\n' >scripts/plugin-bundles.txt
printf '#!/usr/bin/env bash\necho a\n' >lib/a.sh
printf '#!/usr/bin/env bash\n# shellcheck source=../lib/deep/a.sh\n. ../lib/deep/a.sh\n' >plugins/alpha/hooks/relative.sh
printf '# shellcheck shell=bash source-path=SCRIPTDIR/../lib/deep\n# shellcheck source=a.sh\n. ../lib/deep/a.sh\n' >plugins/alpha/hooks/directive.sh
cp plugins/alpha/hooks/relative.sh plugins/beta/hooks/unbundled.sh
printf '#!/usr/bin/env bash\necho $1\n' >scripts/finding.sh

run() {
  OUT="$(bash "$SELF_DIR/shellcheck-scripts.sh" "$@" 2>&1)"
  RC=$?
}
expect() {
  if [[ "$RC" == "$2" && "$OUT" == *"$3"* ]]; then ok "$1"; else bad "$1" "rc=$RC out=$OUT"; fi
}

run rc plugins/alpha/hooks/relative.sh plugins/alpha/hooks/directive.sh
expect "a script finds the bundled file that its plugin lacks in the checkout" 0 ""
run rc plugins/beta/hooks/unbundled.sh plugins/alpha/hooks/relative.sh
expect "a script of another plugin does not find that file, also beside one that does" 1 "SC1091"
run rc scripts/finding.sh plugins/alpha/hooks/relative.sh
expect "a finding fails the run and keeps the path of the checkout" 1 "In scripts/finding.sh line 2"
rm scripts/plugin-bundles.txt
run rc plugins/alpha/hooks/relative.sh
expect "without a bundle manifest nothing is checked, and the output names the cause" 3 "is not a regular file"
expect "the last line gives the fix" 3 "no script was checked. Fix: "
run rc
expect "no script is a usage error" 2 "Usage: scripts/shellcheck-scripts.sh"

test_harness::report
