#!/usr/bin/env bash
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$HERE/tick.sh"
TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

# shellcheck source=plugins/playbooks/lib/test-helpers.sh
source "${HERE%/*/*/*}/lib/test-helpers.sh"

mkdir -p "$TMP/bin"
cat >"$TMP/bin/gh" <<'EOF'
#!/usr/bin/env bash
case "$*" in
"pr view --json body")
  # Not --rawfile: a native jq.exe opens that file in text mode and drops every CR.
  # -R -s reads stdin, which -b switches to binary there.
  case $OSTYPE in msys* | cygwin*) b=-b ;; *) b= ;; esac
  jq ${b:+"$b"} -Rs '{body: .}' <"$GH_BODY"
  ;;
"pr edit --body-file -") if [[ -n ${GH_DROP-} ]]; then cat >/dev/null; else cat >"$GH_BODY"; fi ;;
*) printf 'gh stub: unexpected: %s\n' "$*" >&2; exit 64 ;;
esac
EOF
chmod +x "$TMP/bin/gh"

body() {
  printf '%s\r\n' 'No related issue: sweep' '## Summary' '<!-- repo-sweep:begin playbook=fixture -->' \
    '- [x] one: p:a@1.0, committed abc1234' '- [ ] two-b: p:z' "$1" "$2" '<!-- repo-sweep:end -->' '' \
    'Not run:'
  printf '%s' '- [ ] four: p:q'
}
body '- [ ] two: p:b, p:c' '- [x] three: p:d' >"$TMP/body"
reset_body() { body '- [ ] two: p:b, p:c' '- [ ] four: p:q' >"$TMP/body"; }
assert_body() {
  if cmp -s "$2" "$TMP/body"; then pass "$1"; else fail "$1" "$(od -c "$2" | tail -3)" "$(od -c "$TMP/body" | tail -3)"; fi
}
run() {
  out=$(PATH="$TMP/bin:$PATH" GH_BODY="$TMP/body" bash "$SCRIPT" "$@" 2>"$TMP/err")
  rc=$?
}

run two in-progress
assert_eq "in-progress: exit 0, prints the new line" "0 - [~] two: p:b, p:c" "$rc $out"
body '- [~] two: p:b, p:c' '- [x] three: p:d' >"$TMP/want"
assert_body "in-progress: only that line changed, CRLF and other bytes kept" "$TMP/want"

run two in-progress
assert_eq "in-progress again (resume): exit 0" "0" "$rc"

run two committed abc1234 p:b@1.0 p:c@2.0
assert_eq "committed: exit 0" "0 - [x] two: p:b@1.0, p:c@2.0, committed abc1234" "$rc $out"
run three no-findings p:d@1
assert_eq "no-findings on a bare web-UI [x]" "0 - [x] three: p:d@1, no findings" "$rc $out"
body '- [x] two: p:b@1.0, p:c@2.0, committed abc1234' '- [x] three: p:d@1, no findings' >"$TMP/want"
assert_body "committed and no-findings: body bytes as expected" "$TMP/want"

cp "$TMP/body" "$TMP/before"
run two committed abc1234 p:b@1.0
assert_eq "already done: exit 1" "1" "$rc"
run nope in-progress
assert_eq "missing id: exit 1" "1" "$rc"
run four in-progress
assert_eq "id only outside the markers: exit 1" "1" "$rc"
assert_body "failed ticks leave the body alone" "$TMP/before"

GH_DROP=1 run two-b in-progress
assert_eq "edit that does not land: exit 1" "1" "$rc"
case "$(cat "$TMP/err")" in *"did not land"*) pass "edit that does not land: stderr says so" ;; *) fail "did not land stderr" "*did not land*" "$(cat "$TMP/err")" ;; esac

reset_body
run four partial '2 .mjs files uncovered' p:q@2.0
assert_eq "partial coverage tick" "0 - [x] four: p:q@2.0, no findings, partial coverage: 2 .mjs files uncovered" "$rc $out"
reset_body
run four not-applicable 'no tracked tests' p:q@2.0
assert_eq "not-applicable rejects a version: exit 2" "2" "$rc"
run four not-applicable
assert_eq "not-applicable needs evidence: exit 2" "2" "$rc"
run four not-applicable 'no tests, none'
assert_eq "not-applicable rejects a comma in the evidence: exit 2" "2" "$rc"
run four not-applicable 'no tracked tests'
assert_eq "not-applicable" "0 - [x] four: not applicable: no tracked tests" "$rc $out"
cp "$TMP/body" "$TMP/before"
run four not-applicable 'no tracked tests'
assert_eq "not-applicable line already done: exit 1" "1" "$rc"
assert_body "second not-applicable tick leaves the body alone" "$TMP/before"
reset_body
run four report-only 3 p:q@2.0
assert_eq "report-only" "0 - [x] four: p:q@2.0, no fix-eligible findings (3 report-only)" "$rc $out"

reset_body
run four --partial '2 files uncovered' committed abc1234 p:q@2.0
assert_eq "--partial with committed" "0 - [x] four: p:q@2.0, committed abc1234, partial coverage: 2 files uncovered" "$rc $out"
cp "$TMP/body" "$TMP/before"
run four in-progress
assert_eq "committed line with the suffix cannot be re-ticked: exit 1" "1" "$rc"
run four report-only 1 p:q@2.0
assert_eq "committed line with the suffix cannot be overwritten: exit 1" "1" "$rc"
assert_body "re-tick leaves the body alone" "$TMP/before"

reset_body
run four --partial 'docs only' report-only 3 p:q@2.0
assert_eq "--partial with report-only keeps the count" "0 - [x] four: p:q@2.0, no fix-eligible findings (3 report-only), partial coverage: docs only" "$rc $out"
run four in-progress
assert_eq "report-only line with the suffix cannot be re-ticked: exit 1" "1" "$rc"

reset_body
run four partial 'docs only' p:q@2.0
assert_eq "partial mode still reads as zero findings" "0 - [x] four: p:q@2.0, no findings, partial coverage: docs only" "$rc $out"
run four in-progress
assert_eq "no-findings line with the suffix cannot be re-ticked: exit 1" "1" "$rc"

reset_body
run four declined 2 p:q@2.0
assert_eq "declined" "0 - [x] four: p:q@2.0, findings declined (2)" "$rc $out"
cp "$TMP/body" "$TMP/before"
run four in-progress
assert_eq "declined line cannot be re-ticked: exit 1" "1" "$rc"
assert_body "declined re-tick leaves the body alone" "$TMP/before"
reset_body
run four --partial 'docs only' declined 2 p:q@2.0
assert_eq "--partial with declined keeps the count" "0 - [x] four: p:q@2.0, findings declined (2), partial coverage: docs only" "$rc $out"
run four in-progress
assert_eq "declined line with the suffix cannot be re-ticked: exit 1" "1" "$rc"

reset_body
run four filed https://github.com/o/r/issues/9 p:q@2.0
assert_eq "filed" "0 - [x] four: p:q@2.0, filed https://github.com/o/r/issues/9" "$rc $out"
reset_body
run two filed https://github.com/o/r/issues/9 p:b@1
body '- [x] two: p:b@1, filed https://github.com/o/r/issues/9' '- [ ] four: p:q' >"$TMP/want"
assert_body "filed: only that line changed, CRLF and other bytes kept" "$TMP/want"
cp "$TMP/body" "$TMP/before"
run two in-progress
assert_eq "filed line cannot be re-ticked: exit 1" "1" "$rc"
assert_body "filed re-tick leaves the body alone" "$TMP/before"
reset_body
run four --partial 'docs only' filed https://github.com/o/r/issues/9 p:q@2.0
assert_eq "--partial with filed" "0 - [x] four: p:q@2.0, filed https://github.com/o/r/issues/9, partial coverage: docs only" "$rc $out"
run four in-progress
assert_eq "filed line with the suffix cannot be re-ticked: exit 1" "1" "$rc"

make_text_jq "$TMP/textjq"
body '- [ ] two: p:b, p:c' '- [x] three: p:d' >"$TMP/body"
PATH="$TMP/textjq:$PATH" REPO_SWEEP_OSTYPE=linux-gnu run two in-progress
body '- [~] two: p:b, p:c' '- [x] three: p:d' >"$TMP/want"
if cmp -s "$TMP/want" "$TMP/body"; then fail "text-mode jq control: the fake adds CRs" "changed bytes" "bytes kept"; else
  pass "text-mode jq control: without -b the body gains CRs"
fi
body '- [ ] two: p:b, p:c' '- [x] three: p:d' >"$TMP/body"
PATH="$TMP/textjq:$PATH" REPO_SWEEP_OSTYPE=msys run two in-progress
assert_eq "text-mode jq on msys: exit 0, prints the new line" "0 - [~] two: p:b, p:c" "$rc $out"
assert_body "text-mode jq on msys: only that line changed, CRLF kept" "$TMP/want"

usage_cases=(
  "four filed p:q@1"
  "four filed notaurl p:q@1"
  "four filed https://x.io/a,b p:q@1"
  "four filed https://x.io/a p:q"
  "four filed https://x.io/a"
  "four --partial x filed p:q@1"
  "four declined x p:q@1"
  "four declined p:q@1"
  "four declined 2"
  "four --partial x declined y p:q@1"
  "four --partial x no-findings p:q@1"
  "four --partial x in-progress"
  "four --partial x partial y p:q@1"
  "four --partial x not-applicable y"
  "four --partial a,b committed abc1234 p:q@1"
  "four --partial x"
  "four --partial"
  "two"
  "two in-progress p:b@1"
  "two committed xyz p:b@1"
  "two committed abc1234"
  "two no-findings p:b"
  "two done p:b@1"
)
for bad in "${usage_cases[@]}"; do
  read -ra args <<<"$bad"
  run "${args[@]}"
  assert_eq "usage: tick.sh $bad: exit 2" "2" "$rc"
done
run four filed 'https://x.io/a b' p:q@1
assert_eq "usage: URL with a space: exit 2" "2" "$rc"

assert_gh_cool_down "$TMP/cool" bash "$SCRIPT" two in-progress

finish tick.test.sh
