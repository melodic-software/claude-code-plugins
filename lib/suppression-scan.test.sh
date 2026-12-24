#!/usr/bin/env bash
# test-scope: lib/suppression_lex.py
# shellcheck disable=SC2016 # `$(...)` and backticks here are fixture text, never expanded
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCANNER="$SCRIPT_DIR/suppression-scan.py"
PY="${PYTHON:-python3}"

TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

FAILED=0
CASE_NUM=0
pass() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'PASS: %s\n' "$1"
}
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n  detail: %s\n' "$1" "$2" >&2
}
assert_eq() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "expected: [$2], actual: [$3]"; fi
}

summarize() {
  "$PY" -c '
import json, sys
for r in json.load(sys.stdin):
    print("%s:%d %s %s %s" % (r["file"], r["line"], r["tool"], ",".join(r["rules"]) or "-", "yes" if r["justified"] else "no"))
'
}

TREE="$TEST_TMPDIR/tree"
mkdir -p "$TREE"
put() { printf '%s\n' "${@:2}" >"$TREE/$1"; }

put a.js \
  'foo(); // eslint-disable-line no-console -- CLI prints to stdout' \
  '// eslint-disable-next-line no-console' \
  '/* eslint-disable */' \
  'bar(); // eslint-disable-line -- a reason but no rule id' \
  'const s = "// eslint-disable-line no-console";'
put b.ts \
  '// @ts-expect-error the fixture passes a string on purpose' \
  '// @ts-ignore' \
  'const t = "// @ts-ignore";'
put c.py \
  'x = 1  # noqa: E501 long URL in an example' \
  'y = 2  # noqa: E501' \
  'z = 3  # noqa' \
  'import os  # type: ignore[import-untyped]  # stubs are not published' \
  'def f(a, b, c, d, e, g):  # pylint: disable=too-many-arguments' \
  '    v = a._p  # pyright: ignore[reportPrivateUsage]  # the test reads the private cache' \
  '# ruff: noqa: E402' \
  's = "# noqa: E501"' \
  'DOC = """' \
  '    # noqa: E501 inside a docstring' \
  '"""' \
  'import sys  # type: ignore' \
  'w = 4  # pyright: ignore' \
  'def g(a, b, c, d, e, h):  # pylint: disable=too-many-arguments  # the signature mirrors a C API' \
  '# ruff: noqa: F401 re-exports for the public API'
put d.sh \
  '# shellcheck disable=SC2086 # word splitting is wanted here' \
  '# shellcheck disable=SC2034,SC2154' \
  'echo "# shellcheck disable=SC2086"' \
  "cat <<'EOF'" \
  "it's a heredoc line" \
  'EOF' \
  '# shellcheck disable=SC2155 # the value is exported as soon as it is read'
put e.cs \
  '#pragma warning disable CS0618 // the replacement API is not on net48' \
  '#pragma warning disable CS0168' \
  '[SuppressMessage("Design", "CA1031:DoNotCatchGeneralExceptionTypes", Justification = "the worker logs and retries")]' \
  '[SuppressMessage("Design", "CA1062")]' \
  '[SuppressMessage(' \
  '    "Style", "IDE0060:Remove unused parameter",' \
  '    Justification = "kept for the interface")]' \
  'var m = "[SuppressMessage(\"Design\", \"CA1062\")]";'
put f.go \
  'defer f.Close() //nolint:errcheck // a read-only file has nothing to flush' \
  'x := y //nolint' \
  's := "//nolint:errcheck"' \
  'y := z // nolint:errcheck'
put g.ps1 \
  "[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '', Justification = 'interactive console output')]" \
  "[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]" \
  "Write-Output \"SuppressMessageAttribute('PSAvoidUsingWriteHost', '')\""
put h.md \
  '<!-- markdownlint-disable-next-line MD013 --> <!-- the table row cannot wrap -->' \
  '<!-- markdownlint-disable MD033 -->' \
  'Use `<!-- markdownlint-disable MD013 -->` sparingly.' \
  '```html' \
  '<!-- markdownlint-disable MD041 -->' \
  '```'
put i.rb \
  'def call # rubocop:disable Metrics/MethodLength -- the state machine reads top to bottom' \
  '# rubocop:todo Style/Documentation, Layout/LineLength'
put j.java \
  '@SuppressWarnings("unchecked") // the generic array comes from a raw legacy API' \
  '@SuppressWarnings({"rawtypes", "unchecked"})' \
  'String s = "@SuppressWarnings(\"unchecked\")";'

expected="a.js:1 eslint no-console yes
a.js:2 eslint no-console no
a.js:3 eslint - no
a.js:4 eslint - no
b.ts:1 typescript - yes
b.ts:2 typescript - no
c.py:1 noqa E501 yes
c.py:2 noqa E501 no
c.py:3 noqa - no
c.py:4 mypy import-untyped yes
c.py:5 pylint too-many-arguments no
c.py:6 pyright reportPrivateUsage yes
c.py:7 ruff E402 no
c.py:12 mypy - no
c.py:13 pyright - no
c.py:14 pylint too-many-arguments yes
c.py:15 ruff F401 yes
d.sh:1 shellcheck SC2086 yes
d.sh:2 shellcheck SC2034,SC2154 no
d.sh:7 shellcheck SC2155 yes
e.cs:1 csharp CS0618 yes
e.cs:2 csharp CS0168 no
e.cs:3 csharp CA1031 yes
e.cs:4 csharp CA1062 no
e.cs:5 csharp IDE0060 yes
f.go:1 golangci-lint errcheck yes
f.go:2 golangci-lint - no
g.ps1:1 powershell PSAvoidUsingWriteHost yes
g.ps1:2 powershell PSUseShouldProcessForStateChangingFunctions no
h.md:1 markdownlint MD013 yes
h.md:2 markdownlint MD033 no
i.rb:1 rubocop Metrics/MethodLength yes
i.rb:2 rubocop Style/Documentation,Layout/LineLength no
j.java:1 java unchecked yes
j.java:2 java rawtypes,unchecked no"

out="$(cd "$TREE" && "$PY" "$SCANNER" .)"
assert_eq "inventory exits 0" 0 "$?"
assert_eq "the catalog finds every marker with its rules and justification, and none in a string, code span or fence" \
  "$expected" "$(printf '%s' "$out" | summarize)"

reasons="$(printf '%s' "$out" | "$PY" -c '
import json, sys
for r in json.load(sys.stdin):
    if r["file"] in ("a.js", "c.py") and r["line"] in (1, 4):
        print("%s:%d %s" % (r["file"], r["line"], r["reason"]))
')"
assert_eq "the reason is the text after the rule ids" \
  "a.js:1 CLI prints to stdout
a.js:4 a reason but no rule id
c.py:1 long URL in an example
c.py:4 stubs are not published" "$reasons"

out="$(cd "$TREE" && "$PY" "$SCANNER" --count a.js)"
assert_eq "--count prints both lines" "suppressions=4
unjustified=3" "$out"

printf '%s\n' '# listed correctness rules' 'no-console' '' 'sc2086' >"$TEST_TMPDIR/rules"
out="$(cd "$TREE" && "$PY" "$SCANNER" --correctness-rules "$TEST_TMPDIR/rules" a.js d.sh |
  "$PY" -c '
import json, sys
print(" ".join("%s:%d" % (r["file"], r["line"]) for r in json.load(sys.stdin) if r["correctness"]))
')"
assert_eq "--correctness-rules flags each record naming a listed rule, case-insensitively" "a.js:1 a.js:2 d.sh:1" "$out"

out="$(cd "$TREE" && "$PY" "$SCANNER" --count --correctness-rules "$TEST_TMPDIR/rules" a.js d.sh)"
assert_eq "--count adds the correctness line when rules are listed" "suppressions=7
unjustified=4
correctness=3" "$out"

EVD="$TEST_TMPDIR/evidence"
mkdir -p "$EVD"
putv() { printf '%s\n' "${@:2}" >"$EVD/$1"; }
putv cov.js \
  '/* istanbul ignore next */' \
  '/* istanbul ignore next: the CLI entry is covered by an end-to-end run */' \
  '/* c8 ignore start */' \
  '/* c8 ignore next 2 */ // the exit path is tested elsewhere' \
  'const s = "/* istanbul ignore next */";' \
  '// explains why istanbul ignore next is banned' \
  'const t = "/* c8 ignore start */";'
putv cov.py \
  'def f():  # pragma: no cover' \
  'def g():  # pragma: no cover  # only reached on Windows' \
  's = "# pragma: no cover"' \
  'if x:  # pragma: no branch' \
  'def h():  # pragma no cover' \
  'def i():  # pragma: nocover' \
  'if y:  # pragma nobranch' \
  'def j():  # Pragma no cover'
putv mut.js \
  '// Stryker disable next-line EqualityOperator: the <= mutant is equivalent' \
  '// Stryker disable all' \
  '// Stryker restore all' \
  'const m = "// Stryker disable all";'
putv sec.js \
  'foo(); // nosemgrep: example.rule-id' \
  'const n = "// nosemgrep: example.rule-id";'
putv sec.py \
  'os.system(cmd)  # nosec B605, B607 the command is a fixed literal' \
  'h = md5(x)  # nosec' \
  's = "# nosec"' \
  'x = f(y)  # nosemgrep: example.rule-id  # the argument is a fixed literal' \
  'token = "example"  # gitleaks:allow' \
  'token = "example"  # fixture credential; gitleaks:allow' \
  's = "gitleaks:allow"' \
  'h = "x"  # nosec B105 gitleaks:allow' \
  'p = "x"  # noqa: S105 gitleaks:allow' \
  'q = f(z)  # nosec: B602 the argv is a fixed literal' \
  'password = "x"  # nosec B105 fixture credential gitleaks:allow'
putv sec.sh \
  'run "$cmd" # nosemgrep' \
  'echo "# nosemgrep: example.rule-id"'
out="$(cd "$EVD" && "$PY" "$SCANNER" . | summarize)"
assert_eq "each coverage, mutation and security directive is found with its rules and justification, and none in prose or, except the marker Gitleaks reads anywhere on a line, in a string" \
  "cov.js:1 istanbul - no
cov.js:2 istanbul - yes
cov.js:3 c8 - no
cov.js:4 c8 - yes
cov.py:1 coverage.py - no
cov.py:2 coverage.py - yes
cov.py:4 coverage.py - no
cov.py:5 coverage.py - no
cov.py:6 coverage.py - no
cov.py:7 coverage.py - no
mut.js:1 stryker EqualityOperator yes
mut.js:2 stryker - no
sec.js:1 semgrep example.rule-id no
sec.py:1 bandit B605,B607 yes
sec.py:2 bandit - no
sec.py:4 semgrep example.rule-id yes
sec.py:5 gitleaks - no
sec.py:6 gitleaks - yes
sec.py:7 gitleaks - no
sec.py:8 bandit B105 no
sec.py:8 gitleaks - no
sec.py:9 gitleaks - no
sec.py:9 noqa S105 no
sec.py:10 bandit B602 yes
sec.py:11 bandit B105 yes
sec.py:11 gitleaks - yes
sec.sh:1 semgrep - no" "$out"

CI_SEC="$TEST_TMPDIR/ci-sec"
mkdir -p "$CI_SEC"
putc() { printf '%s\n' "${@:2}" >"$CI_SEC/$1"; }
putc ci.yml \
  'jobs:' \
  '  build:' \
  '    steps:' \
  '      - uses: actions/checkout@v4 # zizmor: ignore[artipacked]' \
  '      - uses: actions/checkout@v4 # zizmor: ignore[unpinned-uses, artipacked] # pinned in template' \
  '      # workflow dispatches a trusted internal reusable workflow' \
  '      - uses: org/repo/.github/workflows/ci.yml@main # zizmor: ignore[unpinned-uses]' \
  '      - run: echo "# zizmor: ignore[template-injection]"' \
  '      - run: '\''# zizmor: ignore[template-injection]'\''' \
  '      - name: checkov # checkov:skip=CKV_GHA_7:workflow_dispatch inputs validated in script' \
  '      - name: checkov-bare # checkov:skip=CKV_GHA_7' \
  '      - name: trivy-just # trivy:ignore:AVD-DS-0002 needed for root build' \
  '      - name: trivy-exp-only # trivy:ignore:AVD-DS-0002:exp:2027-01-01' \
  '      - name: trivy-exp-just # trivy:ignore:AVD-DS-0002:exp:2027-01-01 temporary while base updates' \
  "      - run: echo it's done # zizmor: ignore[template-injection]"
putc main.tf \
  'resource "aws_s3_bucket" "b" {' \
  '  # checkov:skip=CKV_AWS_20:public static assets bucket' \
  '  # checkov:skip=CKV_AWS_21' \
  '  # trivy:ignore:AVD-AWS-0086,AVD-AWS-0087' \
  '  # bucket is intentionally public' \
  '  # tfsec:ignore:aws-s3-enable-bucket-encryption' \
  '  // tfsec:ignore:aws-s3-enable-versioning' \
  '  acl = "# checkov:skip=CKV_AWS_20"' \
  '}'
putc Dockerfile \
  'FROM alpine:3.20' \
  '# trivy:ignore:AVD-DS-0002 # build stage requires root' \
  '# checkov:skip=CKV_DOCKER_2' \
  'RUN echo "# trivy:ignore:AVD-DS-0002"' \
  "RUN echo it's done # trivy:ignore:AVD-DS-0002"
putc notes.md \
  '```yaml' \
  '- uses: actions/checkout@v4 # zizmor: ignore[artipacked]' \
  '```'
out="$(cd "$CI_SEC" && "$PY" "$SCANNER" . | summarize)"
assert_eq "CI and IaC security scanner markers are found with rules and justification, and none in strings or fences" \
  "Dockerfile:2 trivy AVD-DS-0002 yes
Dockerfile:3 checkov CKV_DOCKER_2 no
Dockerfile:5 trivy AVD-DS-0002 no
ci.yml:4 zizmor artipacked no
ci.yml:5 zizmor unpinned-uses,artipacked yes
ci.yml:7 zizmor unpinned-uses yes
ci.yml:10 checkov CKV_GHA_7 yes
ci.yml:11 checkov CKV_GHA_7 no
ci.yml:12 trivy AVD-DS-0002 yes
ci.yml:13 trivy AVD-DS-0002 no
ci.yml:14 trivy AVD-DS-0002 yes
ci.yml:15 zizmor template-injection no
main.tf:2 checkov CKV_AWS_20 yes
main.tf:3 checkov CKV_AWS_21 no
main.tf:4 trivy AVD-AWS-0086,AVD-AWS-0087 no
main.tf:6 tfsec aws-s3-enable-bucket-encryption yes
main.tf:7 tfsec aws-s3-enable-versioning no" "$out"

FORMS="$TEST_TMPDIR/forms"
mkdir -p "$FORMS"
putf() { printf '%s\n' "${@:2}" >"$FORMS/$1"; }
putf combined.sh \
  '# shellcheck shell=bash disable=SC2086' \
  '# shellcheck source=/dev/null disable=SC2034 # read by the caller' \
  '# shellcheck source="a b.sh" disable="SC2046"' \
  '# shellcheck disable=SC2154 source=/dev/null disable=SC2059,SC2016' \
  '# shellcheck shell=bash source=disable' \
  'x=1 # spellchecker:disable-line' \
  'y=1 # editorconfig-checker-disable-line the table is aligned'
putf forms.py \
  'import os  # NOQA: F401' \
  '# flake8: noqa' \
  '# flake8: noqa: F401 re-exports' \
  '# ruff: NoQA: E402' \
  '# ruff: file-ignore[F401]' \
  '# ruff: disable[E501, F841]' \
  '# ruff: enable[E501, F841]' \
  'import sys  # ruff: ignore[F401]  # imported for its side effects' \
  'x = y  # ty: ignore[unresolved-reference]' \
  '# mypy: ignore-errors' \
  '# mypy: disable-error-code="misc"' \
  '# pylint: skip-file' \
  'eval(x)  # ast-grep-ignore: no-eval'
putf forms.ts \
  '/// @ts-ignore' \
  '// biome-ignore lint/suspicious/noConsole: the CLI prints' \
  '// biome-ignore-all lint/style/noVar: generated' \
  '// biome-ignore-start lint/style/noVar: generated' \
  '// biome-ignore-end lint/style/noVar: generated' \
  '// ast-grep-ignore: no-x, no-y'
putf forms.css '/* biome-ignore lint/style/noX: the vendor needs it */'
putf forms.jsonc '// biome-ignore lint/style/noX: the vendor needs it'
putf forms.lua \
  '-- selene: allow(unused_variable, shadowing)' \
  '--# selene: allow(unused_variable)' \
  '-- selene: deny(unused_variable)' \
  '-- stylua: ignore' \
  '--[=[ stylua: ignore start ]=]' \
  '-- stylua: ignore end' \
  '-- stylua: ignore this table' \
  '--[=[ a ]]' \
  '-- stylua: ignore' \
  ']=]' \
  'local s = "-- stylua: ignore"'
putf forms.yml \
  'a: b # yamllint disable-line rule:line-length rule:colons' \
  '# yamllint disable' \
  '# yamllint enable'
putf forms.toml 'key = "x" # spellchecker:disable-line'
putf Dockerfile \
  '# hadolint ignore=DL3008,DL3009 # the versions come from the base image' \
  '# hadolint global ignore=DL3015'
putf forms.go \
  'f() // #nosec G204 G304 -- the argument is a constant' \
  'g() //#nosec' \
  'h() /* #nosec G401 */'
putf forms.md \
  'The pin <!-- spellchecker:off -->`92d436ba`<!-- spellchecker:on --> moved.' \
  '<!-- MARKDOWNLINT-DISABLE MD034 -->' \
  '<!-- markdownlint-configure-file' \
  '{ "MD013": { "tables": false }, "MD034": false, "MD033": { "enabled": false } }' \
  '-->' \
  '<!-- markdownlint-configure-file {' \
  '-->'
out="$(cd "$FORMS" && "$PY" "$SCANNER" . | summarize)"
assert_eq "each tool's further directive spellings are found, and none that the tool itself ignores" \
  "Dockerfile:1 hadolint DL3008,DL3009 yes
Dockerfile:2 hadolint DL3015 no
combined.sh:1 shellcheck SC2086 no
combined.sh:2 shellcheck SC2034 yes
combined.sh:3 shellcheck SC2046 no
combined.sh:4 shellcheck SC2154,SC2059,SC2016 no
combined.sh:6 typos - no
combined.sh:7 editorconfig-checker - yes
forms.css:1 biome lint/style/noX yes
forms.go:1 gosec G204,G304 yes
forms.go:2 gosec - no
forms.go:3 gosec G401 no
forms.jsonc:1 biome lint/style/noX yes
forms.lua:1 selene unused_variable,shadowing no
forms.lua:2 selene unused_variable no
forms.lua:4 stylua - no
forms.lua:5 stylua - no
forms.md:1 typos - no
forms.md:2 markdownlint MD034 no
forms.md:3 markdownlint MD034,MD033 no
forms.py:1 noqa F401 no
forms.py:2 flake8 - no
forms.py:3 flake8 F401 yes
forms.py:4 ruff E402 no
forms.py:5 ruff F401 no
forms.py:6 ruff E501,F841 no
forms.py:8 ruff F401 yes
forms.py:9 ty unresolved-reference no
forms.py:10 mypy - no
forms.py:11 mypy misc no
forms.py:12 pylint - no
forms.py:13 ast-grep no-eval no
forms.toml:1 typos - no
forms.ts:1 typescript - no
forms.ts:2 biome lint/suspicious/noConsole yes
forms.ts:3 biome lint/style/noVar yes
forms.ts:4 biome lint/style/noVar yes
forms.ts:6 ast-grep no-x,no-y no
forms.yml:1 yamllint line-length,colons no
forms.yml:2 yamllint - no" "$out"

WILD="$TEST_TMPDIR/wildcards"
mkdir -p "$WILD"
putw() { printf '%s\n' "${@:2}" >"$WILD/$1"; }
putw a.sh \
  '# shellcheck disable=all # the words are split' \
  '# shellcheck disable=SC1000-SC9999 # the words are split' \
  '# shellcheck disable=SC2086,all # the words are split'
putw a.ts \
  '// biome-ignore lint: the vendor needs it' \
  '// biome-ignore lint/style: the vendor needs it'
putw a.py 'x = 1  # pylint: disable=all  # the names mirror a C API'
putw a.go 'f() //nolint:all // nothing to flush'
putw A.java '@SuppressWarnings("all") // generated by the schema compiler'
out="$(cd "$WILD" && "$PY" "$SCANNER" . | summarize)"
assert_eq "a wildcard names no rule, so a reason does not justify it" \
  "A.java:1 java - no
a.go:1 golangci-lint - no
a.py:1 pylint - no
a.sh:1 shellcheck - no
a.sh:2 shellcheck - no
a.sh:3 shellcheck SC2086 no
a.ts:1 biome - no
a.ts:2 biome - no" "$out"

ABOVE="$TEST_TMPDIR/reason-above"
mkdir -p "$ABOVE"
puta() { printf '%s\n' "${@:2}" >"$ABOVE/$1"; }
puta a.py \
  'x = 1  # spellchecker:disable-line the vendor spells it so' \
  '' \
  '# The vendor spells it so.' \
  'y = 1  # spellchecker:disable-line'
puta a.js 'x(); /* eslint-disable-line no-eval */ /* eslint-enable no-eval */'
puta a.lua '-- The host reads these columns.' '-- stylua: ignore'
puta a.md '<!-- markdownlint-configure-file { "MD013": false } --> <!-- the tables are generated -->'
puta c.md '<!-- the tables are generated -->' '<!-- markdownlint-configure-file { "default": false } -->'
puta b.md '<!-- the tables are generated -->' '<!-- markdownlint-configure-file { "MD013": false } -->'
puta a.cs '#pragma warning disable CS1 // nosemgrep' '#pragma warning disable CS2 // nosemgrep // the value is unused'
puta A.java '@SuppressWarnings("unchecked") // ast-grep-ignore: no-x'
puta a.yml '# The URL cannot wrap.' 'a: b # yamllint disable-line rule:line-length'
out="$(cd "$ABOVE" && "$PY" "$SCANNER" . | summarize)"
assert_eq "a tool that reads its whole comment takes a reason from the line above only, and an end marker or another directive is no reason" \
  "A.java:1 ast-grep no-x no
A.java:1 java unchecked no
a.cs:1 csharp CS1 no
a.cs:1 semgrep - no
a.cs:2 csharp CS2 yes
a.cs:2 semgrep - no
a.js:1 eslint no-eval no
a.lua:2 stylua - yes
a.md:1 markdownlint MD013 no
a.py:1 typos - no
a.py:4 typos - yes
a.yml:2 yamllint line-length yes
b.md:2 markdownlint MD013 yes
c.md:2 markdownlint - no" "$out"

LONG="$TEST_TMPDIR/long-strings"
mkdir -p "$LONG"
putg() { printf '%s\n' "${@:2}" >"$LONG/$1"; }
putg a.lua \
  'local example = [[' \
  '-- stylua: ignore' \
  '-- selene: allow(unused_variable)' \
  ']]' \
  'local nested = [=[ ]] -- stylua: ignore' \
  '-- stylua: ignore' \
  ']=] -- selene: allow(shadowing)' \
  'local path = [[C:\]] -- selene: allow(unused_variable)' \
  'local item = list[index[1]] -- selene: allow(undefined_variable)' \
  '-- stylua: ignore'
out="$(cd "$LONG" && "$PY" "$SCANNER" . | summarize)"
assert_eq "a comment inside a Lua long-bracket string is text, and one after it is a directive" \
  "a.lua:7 selene shadowing no
a.lua:8 selene unused_variable no
a.lua:9 selene undefined_variable no
a.lua:10 stylua - no" "$out"

CONFIGURE="$TEST_TMPDIR/configure-file"
mkdir -p "$CONFIGURE"
putc() { printf '%s\n' "${@:2}" >"$CONFIGURE/$1"; }
putc a.md '<!-- note --> <!-- markdownlint-configure-file {"MD013":false} -->'
putc b.md \
  '<!-- note {} --> <!-- markdownlint-configure-file {' \
  '"MD034": false' \
  '} --> <!-- {"MD001": false} -->'
putc c.md '<!-- markdownlint-configure-file {"MD013":false} --> <!-- markdownlint-configure-file {"MD033":false} -->'
putc d.md '<!--' 'markdownlint-configure-file {' '"MD013": false }' '-->'
out="$(cd "$CONFIGURE" && "$PY" "$SCANNER" . | summarize)"
assert_eq "markdownlint-configure-file is read from its own comment, whatever else is on the line" \
  "a.md:1 markdownlint MD013 no
b.md:1 markdownlint MD034 no
c.md:1 markdownlint MD013 no
c.md:1 markdownlint MD033 no
d.md:2 markdownlint MD013 no" "$out"

LEXED="$TEST_TMPDIR/lexed"
mkdir -p "$LEXED"
putl() { printf '%s\n' "${@:2}" >"$LEXED/$1"; }
putl text.sh \
  "cat <<'EOF'" '# shellcheck disable=SC2086' 'EOF' \
  'cat <<-EOF' $'\t# shellcheck disable=SC2086' $'\tEOF' \
  'echo "' '# shellcheck disable=SC2086' '"' \
  "echo '" '# shellcheck disable=SC2086' "'"
putl text.ps1 '$s = @"' '# spellchecker:off' '"@' "\$s = @'" '# spellchecker:off' "'@"
putl text.toml 'k = """' '# spellchecker:off' '"""'
putl path.toml "k = '''C:\\dir\\'''" '# spellchecker:off'
putl arrow.js 'a.filter((x) => /`/.test(x));' '// @ts-ignore'
putl path.ps1 "\$p = 'C:\\' # spellchecker:off" "\$p = \"C:\\\"" '# spellchecker:off' '$q = "a`"b"' '# spellchecker:off'
putl regex.js 'const r = /`/u;' '// @ts-ignore' 'const c = /[/`]/u;' '// @ts-ignore'
putl nested.js 'const a = `' "<ul>\${l.map((x) => \`it's \${{ x }.x}\`).join('')}</ul>" '`;' '// @ts-ignore'
putl shift.sh '(( x = 1 << bits ))' '# shellcheck disable=SC2086'
putl command.sh 'x="$(' '# shellcheck disable=SC2086' 'ls "$a" (b) )"' '# shellcheck disable=SC2034'
putl opener.sh "x=\"\${x%%'\$('*}\"" '# shellcheck disable=SC2086'
putl delimiter.sh \
  "cat <<'END-X'" "it's fine" 'END-X' '# shellcheck disable=SC2086' \
  'cat <<\END.Y' "it's fine" 'END.Y' '# shellcheck disable=SC2034'
putl backtick.md 'The ` key <!-- markdownlint-disable -->'
putl fence.md '<!-- note' '```js' '-->' '<!-- markdownlint-disable MD013 -->'
putl bom.sh $'\xef\xbb\xbf# shellcheck disable=SC2086'
putl bom.cs $'\xef\xbb\xbf#pragma warning disable CS1591'
putl escaped.sh "x=\$'it\\'s'" '# shellcheck disable=SC2086'
out="$(cd "$LEXED" && "$PY" "$SCANNER" . | summarize)"
assert_eq "text in a string or here-document holds no directive, and tricky code does not hide the directive after it" \
  "arrow.js:2 typescript - no
backtick.md:1 markdownlint - no
bom.cs:1 csharp CS1591 no
bom.sh:1 shellcheck SC2086 no
command.sh:2 shellcheck SC2086 no
command.sh:4 shellcheck SC2034 no
delimiter.sh:4 shellcheck SC2086 no
delimiter.sh:8 shellcheck SC2034 no
escaped.sh:2 shellcheck SC2086 no
fence.md:4 markdownlint MD013 yes
nested.js:4 typescript - no
opener.sh:2 shellcheck SC2086 no
path.ps1:1 typos - no
path.ps1:3 typos - no
path.ps1:5 typos - no
path.toml:2 typos - no
regex.js:2 typescript - no
regex.js:4 typescript - no
shift.sh:2 shellcheck SC2086 no" "$out"

LONG="$TEST_TMPDIR/long"
mkdir -p "$LONG"
"$PY" -I - "$LONG" <<'PYEOF'
import pathlib
import sys

lines = {
    "spaces.js": "// " + " " * 100_000 + "eslint-disable-x",
    "slashes.js": "a/b;" * 50_000 + " // eslint-disable-x",
    "regexes.js": "x = " + "=/[" * 50_000 + " // eslint-disable-x",
    "settings.sh": "# shellcheck " + 'a="b" ' * 20_000 + "disable-x",
    "hashes.sh": "a#" * 50_000 + " # shellcheck disable-x",
    "quotes.yml": "a' " * 50_000 + " # zizmor: ignored",
}
for name, line in lines.items():
    pathlib.Path(sys.argv[1], name).write_text(line + "\n", encoding="utf-8")
PYEOF
out="$(cd "$LONG" && timeout 60 "$PY" "$SCANNER" --count .)"
assert_eq "very long lines are read in linear time" "0:suppressions=0
unjustified=0" "$?:$out"

PRE="$TEST_TMPDIR/preceding"
mkdir -p "$PRE"
putp() { printf '%s\n' "${@:2}" >"$PRE/$1"; }
putp above.sh \
  '#!/usr/bin/env bash' \
  '# shellcheck disable=SC1091' \
  '# jq filters are literal text.' \
  '# shellcheck disable=SC2016' \
  'jq -n "$x"' \
  '# The value is read from the environment,' \
  '#' \
  '# so the linter cannot see it set.' \
  '# shellcheck disable=SC2154' \
  'echo "$v"' \
  '# a comment the blank line separates' \
  '' \
  '# shellcheck disable=SC2086' \
  '# a comment the code line separates' \
  'x=1' \
  '# shellcheck disable=SC2034' \
  '# shellcheck disable=SC2155' \
  '# the inline reason wins over this one' \
  '# shellcheck disable=SC2046 # the words are split on purpose'
putp above.java \
  '// The raw list comes from a legacy API.' \
  '@SuppressWarnings("unchecked")' \
  'class A {}' \
  '/**' \
  ' * Returns the cached list.' \
  ' */' \
  '@SuppressWarnings("rawtypes")' \
  '/// Markdown documentation.' \
  '@SuppressWarnings("serial")' \
  'class C {}' \
  '/** Documents the method. */' \
  '// The cast is checked by the caller.' \
  '@SuppressWarnings("cast")' \
  'class D {}'
putp above.cs \
  '// The method is called through reflection.' \
  '#pragma warning disable CA1822' \
  '// The worker logs and retries.' \
  '[SuppressMessage("Design", "CA1031")]' \
  'class B {}' \
  '/// <summary>Gets the value.</summary>' \
  '[SuppressMessage("Design", "CA1062")]' \
  'public int Get() { return 0; }' \
  '/// <summary>Runs the job.</summary>' \
  '// The job logs and retries.' \
  '[SuppressMessage("Design", "CA1065")]' \
  'public void Run() {}'
putp above.js \
  '// The fixture logs to stdout on purpose.' \
  '// eslint-disable-next-line no-console' \
  'console.log(1);'
putp above.py \
  '# The module is imported for its side effects.' \
  'import x  # noqa: F401' \
  '' \
  '# ruff: noqa: E402'
putp above.md \
  '<!-- the table rows cannot wrap -->' \
  '<!-- markdownlint-disable MD013 -->'
putp tools.sh \
  '# shellcheck shell=bash' \
  '# shellcheck disable=SC2016' \
  'x=1' \
  '# shellcheck source=lib.sh' \
  '# shellcheck disable=SC1091'
putp tools.py \
  '# -*- coding: utf-8 -*-' \
  '# pylint: disable=invalid-name'
putp coding.py \
  '# coding: utf-8' \
  '# pylint: disable=invalid-name' \
  'x = 1' \
  '# vim: set fileencoding=utf-8 :' \
  '# pylint: disable=too-many-lines'
putp tools.go \
  '//go:noinline' \
  '//nolint:unused' \
  'func helper() {}'
putp tools.rb \
  '# frozen_string_literal: true' \
  '# typed: true' \
  '# rubocop:disable Metrics/ClassLength' \
  'x = 1' \
  '# encoding: utf-8' \
  '# rubocop:disable Style/Documentation'
putp checker.py \
  '# pyright: strict' \
  '# pylint: disable=invalid-name' \
  'x = 1' \
  '# mypy: ignore-errors' \
  '# pylint: disable=too-many-lines' \
  'y = 2' \
  '# vim: set ts=4 sw=4 et :' \
  '# pylint: disable=line-too-long'
putp span.md \
  '`example()` <!-- describes the example -->' \
  '<!-- markdownlint-disable MD013 -->'
out="$(cd "$PRE" && "$PY" "$SCANNER" .)"
assert_eq "a comment block directly above a directive is its reason; a blank, code, directive, tool-comment, shebang or C#/Java doc-comment line above is not" \
  "above.cs:2 csharp CA1822 yes
above.cs:4 csharp CA1031 yes
above.cs:7 csharp CA1062 no
above.cs:11 csharp CA1065 yes
above.java:2 java unchecked yes
above.java:7 java rawtypes no
above.java:9 java serial no
above.java:13 java cast yes
above.js:2 eslint no-console yes
above.md:2 markdownlint MD013 yes
above.py:2 noqa F401 yes
above.py:4 ruff E402 no
above.sh:2 shellcheck SC1091 no
above.sh:4 shellcheck SC2016 yes
above.sh:9 shellcheck SC2154 yes
above.sh:13 shellcheck SC2086 no
above.sh:16 shellcheck SC2034 no
above.sh:17 shellcheck SC2155 no
above.sh:19 shellcheck SC2046 yes
checker.py:2 pylint invalid-name no
checker.py:4 mypy - no
checker.py:5 pylint too-many-lines no
checker.py:8 pylint line-too-long no
coding.py:2 pylint invalid-name no
coding.py:5 pylint too-many-lines no
span.md:2 markdownlint MD013 no
tools.go:2 golangci-lint unused no
tools.py:2 pylint invalid-name no
tools.rb:3 rubocop Metrics/ClassLength no
tools.rb:6 rubocop Style/Documentation no
tools.sh:2 shellcheck SC2016 no
tools.sh:5 shellcheck SC1091 no" "$(printf '%s' "$out" | summarize)"
reasons="$(printf '%s' "$out" | "$PY" -c '
import json, sys
for r in json.load(sys.stdin):
    if r["reason"] and r["file"] in ("above.cs", "above.java", "above.js", "above.sh"):
        print("%s:%d %s" % (r["file"], r["line"], r["reason"]))
')"
assert_eq "the block's lines join into one reason, and an inline reason wins" \
  "above.cs:2 The method is called through reflection
above.cs:4 The worker logs and retries
above.cs:11 The job logs and retries
above.java:2 The raw list comes from a legacy API
above.java:13 The cast is checked by the caller
above.js:2 The fixture logs to stdout on purpose
above.sh:4 jq filters are literal text
above.sh:9 The value is read from the environment so the linter cannot see it set
above.sh:19 the words are split on purpose" "$reasons"

MANY="$TEST_TMPDIR/many"
mkdir -p "$MANY"
for i in $(seq 1 1200); do
  if ((i % 2)); then
    printf '%s\n' 'x=1' '# shellcheck disable=SC2086' >"$MANY/f$i.sh"
  else
    printf '%s\n' "# reason $i" '# shellcheck disable=SC2086' >"$MANY/f$i.sh"
  fi
  printf '%s\n' "notes $i" >"$MANY/n$i.txt"
done
out="$(cd "$MANY" && "$PY" "$SCANNER" --count --unread-to "$TEST_TMPDIR/many-unread.txt" .)"
assert_eq "a scan large enough to fan out across workers counts every file" "suppressions=1200
unjustified=600" "$out"
assert_eq "and names every unread file" "1200" "$(grep -c . "$TEST_TMPDIR/many-unread.txt")"
first="$(cd "$MANY" && "$PY" "$SCANNER" .)"
second="$(cd "$MANY" && "$PY" "$SCANNER" .)"
assert_eq "two runs over the same tree print the same document" "$first" "$second"
assert_eq "records come out sorted by file then line" "f1.sh f10.sh f100.sh" \
  "$(printf '%s' "$first" | "$PY" -c '
import json, sys
print(" ".join(r["file"] for r in json.load(sys.stdin)[:3]))
')"

EXC="$TEST_TMPDIR/exc"
mkdir -p "$EXC/src" "$EXC/vendor/deep" "$EXC/gen"
printf '%s\n' 'x = 1  # noqa: E501 kept' 'y = 2  # noqa' >"$EXC/src/app.py"
printf '%s\n' 'x = 1  # noqa: E501' >"$EXC/vendor/lib.py"
printf '%s\n' 'x = 1  # noqa' 'y = 2  # noqa' >"$EXC/vendor/deep/lib.py"
printf '%s\n' 'x = 1  # noqa: F401' >"$EXC/gen/out.py"
printf '%s\n' 'vendor/' '' '*/out.py' >"$TEST_TMPDIR/excludes"

out="$(cd "$EXC" && "$PY" "$SCANNER" --count)"
assert_eq "--count without excludes counts the excluded paths too" "suppressions=6
unjustified=5" "$out"
out="$(cd "$EXC" && "$PY" "$SCANNER" --count --exclude 'vendor/' --exclude '*/out.py')"
assert_eq "--count with --exclude omits the excluded paths" "suppressions=2
unjustified=1" "$out"
out="$(cd "$EXC" && "$PY" "$SCANNER" --count --exclude-from "$TEST_TMPDIR/excludes")"
assert_eq "--exclude-from reads the same globs from a file" "suppressions=2
unjustified=1" "$out"
report="$(cd "$EXC" && "$PY" "$SCANNER" --exclude-from "$TEST_TMPDIR/excludes" | "$PY" -c '
import json, sys
print(len(json.load(sys.stdin)))
')"
assert_eq "the JSON report and --count agree over the same excludes" "2" "$report"
out="$(cd "$EXC" && "$PY" "$SCANNER" --exclude 'app.py' | summarize)"
assert_eq "a glob with no slash matches the basename at any depth" "0" "$(printf '%s\n' "$out" | grep -c 'src/app.py')"
out="$(cd "$EXC" && "$PY" "$SCANNER" --exclude 'vendor/**/lib.py' | summarize)"
assert_eq "a ** segment spans directories" "gen/out.py:1 noqa F401 no
src/app.py:1 noqa E501 yes
src/app.py:2 noqa - no" "$out"
PATHGLOB="$SCRIPT_DIR/../plugins/code-metrics/scripts/pathglob.py"
drift="$(
  "$PY" -I - "$SCANNER" "$PATHGLOB" <<'PYEOF'
import importlib.util, re, sys

def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    sys.modules[name] = mod
    spec.loader.exec_module(mod)
    return mod

scanner = load("suppression_scan", sys.argv[1])
pathglob = load("pathglob", sys.argv[2])
globs = ["vendor/", "**/generated/**", "*/out.py", "app.py", "*.py", "vendor/**/lib.py",
         "/gen", "./src/", "a?.py", "[!a]*.py", "docs/**", "**/lib.py", "src/*.py"]
paths = ["vendor/lib.py", "vendor/deep/lib.py", "vendor", "x/vendor/lib.py", "gen/out.py",
         "gen/sub/out.py", "src/app.py", "app.py", "a1.py", "b1.py", "src/generated/x.py",
         "generated/x.py", "docs/a/b.md", "docs", "lib.py", "src/sub/lib.py", "src/app.py.bak"]
bad = []
checked = 0
for g in globs:
    ours = scanner.glob_regex(g)
    theirs = re.compile(pathglob.translate(g))
    for p in paths:
        if bool(ours.match(p)) != bool(theirs.match(p)):
            bad.append("%s vs %s" % (g, p))
        checked += 1
if bad:
    print("\n".join(bad))
print("checked %d pairs" % checked)
PYEOF
)"
assert_eq "the scanner's glob matcher agrees with pathglob.py on every glob/path pair" "checked 221 pairs" "$drift"

out="$(cd "$EXC" && "$PY" "$SCANNER" --exclude '[z-a]' 2>/dev/null)"
assert_eq "an unusable glob exits 2 with nothing on stdout" "2:" "$?:$out"

REPO="$TEST_TMPDIR/repo"
mkdir -p "$REPO"
g() { git -C "$REPO" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false "$@"; }
g init -q -b main
printf '%s\n' 'a = 1  # noqa: E501' 'b = 2' >"$REPO/old.py"
printf '%s\n' 'm = 1  # noqa: E731' 'n = 2' >"$REPO/m.py"
printf '%s\n' 'r = 1  # noqa: F401' >"$REPO/r.py"
g add -A
g commit -q -m base
g switch -q -c topic
printf '%s\n' 'a = 1  # noqa: E501' 'b = 2' 'c = 3  # noqa: E741' >"$REPO/old.py"
printf '%s\n' 'n = 2' >"$REPO/m.py"
printf '%s\n' 'k = 0' 'm = 1  # noqa: E731' >"$REPO/n.py"
g mv r.py r2.py
printf '%s\n' '# shellcheck disable=SC2086' >"$REPO/with space.sh"
printf '%s\n' '# shellcheck disable=SC2154' >"$REPO/-dash.sh"
printf '%s\n' '# shellcheck disable=SC2034' >"$REPO/\$(touch pwned).sh"
g add -A
g commit -q -m topic
printf '%s\n' 'u = 1  # noqa: E999' >>"$REPO/old.py"

out="$(cd "$REPO" && "$PY" "$SCANNER" --diff main | summarize)"
assert_eq "--diff reports only lines main...HEAD adds; a moved line once, a renamed file's old line not at all" \
  '$(touch pwned).sh:1 shellcheck SC2034 no
-dash.sh:1 shellcheck SC2154 no
n.py:2 noqa E731 no
old.py:3 noqa E741 no
with space.sh:1 shellcheck SC2086 no' "$out"
if [[ -e "$REPO/pwned" ]]; then fail "a file name is never evaluated" "pwned exists"; else pass "a file name is never evaluated"; fi

out="$(cd "$REPO" && "$PY" "$SCANNER" --diff main -- -dash.sh 'with space.sh' | summarize)"
assert_eq "--diff with paths keeps only those files" '-dash.sh:1 shellcheck SC2154 no
with space.sh:1 shellcheck SC2086 no' "$out"

printf '%s\n' 'with space.sh' >"$TEST_TMPDIR/paths"
out="$(cd "$REPO" && "$PY" "$SCANNER" --diff main --paths-from "$TEST_TMPDIR/paths" | summarize)"
assert_eq "--paths-from reads one path per line" 'with space.sh:1 shellcheck SC2086 no' "$out"

out="$(cd "$REPO" && "$PY" "$SCANNER" r2.py | summarize)"
assert_eq "inventory mode still lists the renamed file's suppression" 'r2.py:1 noqa F401 no' "$out"

UNR="$TEST_TMPDIR/unread"
mkdir -p "$UNR/src"
printf '%s\n' 'fn main() {} // allow(dead_code)' >"$UNR/src/lib.rs"
printf '%s\n' 'plain notes' >"$UNR/notes.txt"
printf '\x89PNG\r\n\x1a\n\x00\x00' >"$UNR/logo.png"
printf '%s\n' '#!/usr/bin/env bash' '# shellcheck disable=SC2086' >"$UNR/run"
printf '%s\n' 'x = 1  # noqa: E501' >"$UNR/a.py"
plain="$(cd "$UNR" && "$PY" "$SCANNER" .)"
named="$(cd "$UNR" && "$PY" "$SCANNER" --unread-to "$TEST_TMPDIR/unread.txt" .)"
assert_eq "--unread-to leaves the JSON on stdout unchanged" "$plain" "$named"
assert_eq "--unread-to names each text file with no kind, sorted" 'notes.txt
src/lib.rs' "$(cat "$TEST_TMPDIR/unread.txt")"
counted="$(cd "$UNR" && "$PY" "$SCANNER" --count --unread-to "$TEST_TMPDIR/unread-count.txt" .)"
assert_eq "--count with --unread-to prints the same two lines" "suppressions=2
unjustified=2" "$counted"
assert_eq "and still names the unread files" "2" "$(grep -c . "$TEST_TMPDIR/unread-count.txt")"
(cd "$UNR" && "$PY" "$SCANNER" --unread-to "$TEST_TMPDIR/unread-known.txt" a.py run >/dev/null)
assert_eq "a run with only known files writes an empty list" "file:" "$([[ -f "$TEST_TMPDIR/unread-known.txt" ]] && echo file):$(cat "$TEST_TMPDIR/unread-known.txt" 2>/dev/null)"

UR="$TEST_TMPDIR/unread-repo"
mkdir -p "$UR"
ug() { git -C "$UR" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false "$@"; }
ug init -q -b main
printf '%s\n' 'old' >"$UR/kept.txt"
ug add -A
ug commit -q -m base
ug switch -q -c topic
printf '%s\n' 'fn f() {}' >"$UR/new.rs"
printf '%s\n' 'y = 2  # noqa: E741' >"$UR/b.py"
ug add -A
ug commit -q -m topic
printf 'a = 1\rb = 2\n' >"$UR/lone-cr.py"
ug add -A
ug commit -q -m cr
printf 'import os  # noqa: F401\n' >>"$UR/lone-cr.py"
ug commit -q -am topic
out="$(cd "$UR" && "$PY" "$SCANNER" --diff HEAD~1 | summarize)"
assert_eq "--diff reports an added line after a lone CR" "lone-cr.py:3 noqa F401 no" "$out"
(cd "$UR" && "$PY" "$SCANNER" --diff main --unread-to "$TEST_TMPDIR/unread-diff.txt" >/dev/null)
assert_eq "--diff names only the changed files with no kind" "new.rs" "$(cat "$TEST_TMPDIR/unread-diff.txt")"

CR="$TEST_TMPDIR/cr-only"
mkdir -p "$CR"
printf '#!/usr/bin/env python3\rx = "sh"  # noqa: E501\r' >"$CR/tool"
out="$(cd "$CR" && "$PY" "$SCANNER" --unread-to "$TEST_TMPDIR/unread-cr.txt" tool | summarize)"
assert_eq "an extensionless CR-only file reads its python shebang" "tool:2 noqa E501 no" "$out"
assert_eq "and is not named as unread" "" "$(cat "$TEST_TMPDIR/unread-cr.txt")"

printf 'a = 1\n\f\n# x\342\200\250y\nimport os  # noqa: F401\n' >"$CR/form-feed.py"
out="$(cd "$CR" && "$PY" "$SCANNER" form-feed.py | summarize)"
assert_eq "a form feed or Unicode line separator does not shift line numbers" "form-feed.py:4 noqa F401 yes" "$out"

printf '// header\342\200\250/* eslint-disable no-alert */\n\n// eslint-disable-next-line no-console\n' >"$CR/separator.js"
out="$(cd "$CR" && "$PY" "$SCANNER" separator.js | summarize)"
assert_eq "a line separator ends a JavaScript line comment without shifting line numbers" "separator.js:1 eslint no-alert yes
separator.js:3 eslint no-console no" "$out"

out="$(cd "$UNR" && "$PY" "$SCANNER" --unread-to "$TEST_TMPDIR/no-such-dir/x.txt" . 2>/dev/null)"
assert_eq "an --unread-to file that cannot be written exits 2 with nothing on stdout" "2:" "$?:$out"

expect_usage() {
  local name="$1" out rc
  shift
  out="$(cd "$TREE" && "$PY" "$SCANNER" "$@" 2>/dev/null)"
  rc=$?
  assert_eq "$name exits 2" 2 "$rc"
  assert_eq "$name prints nothing on stdout" "" "$out"
}
expect_usage "an unknown flag" --bogus
expect_usage "a missing path" does-not-exist.py
expect_usage "a missing correctness-rules file" --correctness-rules "$TEST_TMPDIR/none" a.js
expect_usage "a missing paths-from file" --paths-from "$TEST_TMPDIR/none"
out="$(cd "$REPO" && "$PY" "$SCANNER" --diff no-such-ref 2>/dev/null)"
assert_eq "an unknown --diff base exits 2 with nothing on stdout" "2:" "$?:$out"
out="$(cd "$REPO" && "$PY" "$SCANNER" --diff=--output=x 2>/dev/null)"
assert_eq "a --diff base that reads as an option exits 2" "2:" "$?:$out"
if [[ -e "$REPO/x" ]]; then fail "a base that reads as an option writes nothing" "x exists"; else pass "a base that reads as an option writes nothing"; fi
chmod 000 "$TREE/a.js"
if [[ -r "$TREE/a.js" ]]; then
  pass "an unreadable file exits 2 (skipped: this user reads mode 000 files)"
else
  expect_usage "an unreadable file" a.js
fi
chmod 644 "$TREE/a.js"

"$PY" "$SCANNER" --help >"$TEST_TMPDIR/help"
assert_eq "--help exits 0" 0 "$?"
grep -q -- '--correctness-rules' "$TEST_TMPDIR/help"
assert_eq "--help names --correctness-rules" 0 "$?"

lookup_setting() {
  { env -u NODEFAULTCURRENTDIRECTORYINEXEPATH "$PY" -c '
import os, runpy, shutil, sys
find, seen = shutil.which, set()
def which(name):
    seen.add(os.environ.get("NODEFAULTCURRENTDIRECTORYINEXEPATH"))
    return find(name)
shutil.which = which
sys.argv = sys.argv[1:]
sys.path.insert(0, os.path.dirname(sys.argv[0]))
try:
    runpy.run_path(sys.argv[0], run_name="__main__")
finally:
    print(seen, file=sys.stderr)
' "$@" >/dev/null; } 2>&1
}
assert_eq "the Windows git lookup skips the working directory" "{'1'}" "$(cd "$REPO" && lookup_setting "$SCANNER" --count)"

on_windows_python() {
  { "$PY" -c '
import concurrent.futures.process, runpy, shutil, subprocess, sys
sys.platform, sys.version_info = "win32", (3, int(sys.argv[1]))
sys.argv = sys.argv[2:]
sys.path.insert(0, sys.argv[0].rpartition("/")[0])
runpy.run_path(sys.argv[0], run_name="__main__")
' "$@" >/dev/null; } 2>&1
  printf '%s' "$?"
}
assert_eq "Python 3.11 on Windows is refused with what to install" \
  "suppression-scan.py needs Python 3.12 or later, not 3.11: install it from https://www.python.org/downloads/ and run the script with it
2" "$(on_windows_python 11 "$SCANNER" --help)"
assert_eq "Python 3.12 on Windows is accepted" "0" "$(on_windows_python 12 "$SCANNER" --help)"

printf '%d cases, %d failed\n' "$CASE_NUM" "$FAILED"
exit $((FAILED > 0 ? 1 : 0))
