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

mkdir stub
printf '#!/bin/sh\necho 8\n' >stub/nproc
cat >stub/shellcheck <<'STUB'
#!/usr/bin/env bash
script="${*: -1}"
mkdir -p running
: >"running/$$"
live=(running/*)
echo "${#live[@]}" >>live-counts
for ((i = 0; i < 200 && $(wc -l <live-counts) < 4; i++)); do sleep 0.05; done
sleep 0.2
[[ "$script" != scripts/1.sh ]] || sleep 0.5
echo "$script first line"
echo "$script error line" >&2
rm "running/$$"
[[ "$script" != scripts/2.sh ]] || exit 4
[[ "$script" != "${FINDING_IN:-}" ]] || exit 1
STUB
chmod +x stub/nproc stub/shellcheck
scripts=()
for n in 1 2 3 4 5 6 7; do
  scripts+=("scripts/$n.sh")
  printf '#!/usr/bin/env bash\n' >"scripts/$n.sh"
done
PATH="$work/stub:$PATH" run rc "${scripts[@]}"
most_at_once="$(sort -n live-counts | tail -n 1)"
if [[ "$most_at_once" == 4 ]]; then ok "with 8 cores, four scripts are checked at once"; else bad "with 8 cores, four scripts are checked at once" "most at once: $most_at_once"; fi
expect "the output stays grouped by script, in the order of the arguments" 4 "$(printf '%s first line\n%s error line\n' scripts/1.sh scripts/1.sh scripts/2.sh scripts/2.sh scripts/3.sh scripts/3.sh scripts/4.sh scripts/4.sh scripts/5.sh scripts/5.sh scripts/6.sh scripts/6.sh scripts/7.sh scripts/7.sh)"
FINDING_IN=scripts/3.sh PATH="$work/stub:$PATH" run rc "${scripts[@]}"
expect "a finding decides the exit code over an earlier failure" 1 ""

OUT="$(ulimit -f 0 && bash "$SELF_DIR/shellcheck-scripts.sh" rc scripts/finding.sh 2>&1)"
RC=$?
if ((RC != 0)) && [[ "$OUT" == *"scripts/finding.sh was not checked, or its findings are lost"*"Fix: "* ]]; then
  ok "a finding that cannot be written to the temporary folder still fails the run, and the output gives the fix"
else
  bad "a finding that cannot be written to the temporary folder still fails the run, and the output gives the fix" "rc=$RC out=$OUT"
fi

mkdir interrupted
cp stub/nproc interrupted/nproc
cat >interrupted/shellcheck <<'STUB'
#!/usr/bin/env bash
echo "$$" >>started
for ((i = 0; i < 200 && $(wc -l <started) < 4; i++)); do sleep 0.05; done
[[ "${*: -1}" != scripts/1.sh ]] || kill -INT "$PPID"
exec sleep 20
STUB
chmod +x interrupted/shellcheck
reset_interrupt=()
if env --default-signal=INT true 2>/dev/null; then reset_interrupt=(env --default-signal=INT); fi
PATH="$work/interrupted:$PATH" ${reset_interrupt[@]+"${reset_interrupt[@]}"} bash "$SELF_DIR/shellcheck-scripts.sh" rc "${scripts[@]}"
RC=$?
still_running=()
while IFS= read -r pid; do
  if kill -0 "$pid" 2>/dev/null; then still_running+=("$pid"); fi
done <started
if ((RC == 130 && $(wc -l <started) == 4 && ${#still_running[@]} == 0)); then
  ok "an interrupt ends every ShellCheck that is running"
else
  bad "an interrupt ends every ShellCheck that is running" "rc=$RC started=$(wc -l <started) still running=${#still_running[@]}"
fi

test_harness::report
