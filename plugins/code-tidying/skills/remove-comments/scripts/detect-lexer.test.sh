#!/usr/bin/env bash
# test-scope: plugins/code-tidying/skills/remove-comments/scripts/detect.sh plugins/code-tidying/skills/remove-comments/scripts/detect-comments.py plugins/code-tidying/skills/remove-comments/scripts/lib/comment_lexer.py plugins/code-tidying/scripts/comment-census.py plugins/code-tidying/scripts/code-extensions.txt plugins/code-tidying/skills/remove-comments/scripts/comment-census.sh plugins/code-tidying/scripts/comment_census_report.py plugins/code-tidying/scripts/comment_lexers.py plugins/code-tidying/scripts/shell_comments.py plugins/code-tidying/scripts/code-shebang.ere
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DETECT="$SCRIPT_DIR/detect.sh"
TEST_TMPDIR="$(mktemp -d)"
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
  printf 'FAIL: %s\n  expected: %s\n  actual:   %s\n' "$1" "$2" "$3" >&2
}
assert_contains() {
  case "$2" in
    *"$3"*) pass "$1" ;;
    *) fail "$1" "contains: $3" "$2" ;;
  esac
}

NO_PYG="$TEST_TMPDIR/no-pygments"
mkdir -p "$NO_PYG"
printf 'raise ImportError("blocked")\n' >"$NO_PYG/pygments.py"
NO_PYG_PY="$NO_PYG"
if command -v cygpath >/dev/null 2>&1; then
  NO_PYG_PY="$(cygpath -m "$NO_PYG")"
fi

REGEX_TICK="$TEST_TMPDIR/regex-tick.js"
cat >"$REGEX_TICK" <<'EOF'
const re = /`/;
// used to be slow
const s = `value`;
EOF
tick_out="$(bash "$DETECT" "$REGEX_TICK")"
assert_contains "a backtick in a regex literal does not hide a later comment" "$tick_out" $'Finding shape: history-narration\n'
tick_nopyg_out="$(PYTHONPATH="$NO_PYG_PY" bash "$DETECT" "$REGEX_TICK")"
assert_contains "without Pygments, a backtick in a regex literal does not hide a later comment" "$tick_nopyg_out" $'Finding shape: history-narration\n'

SOURCED="$TEST_TMPDIR/sourced"
printf '# shellcheck shell=bash\nx=1\n# used to be slow\n' >"$SOURCED"
sourced_out="$(PYTHONPATH="$NO_PYG_PY" bash "$DETECT" "$SOURCED")"
assert_contains "without Pygments, an extensionless file that names its shell in a shellcheck directive is read" "$sourced_out" $'Finding shape: history-narration\n'

FORMFEED="$TEST_TMPDIR/formfeed.py"
printf 'x = 1\n\x0c\n# used to buffer\n' >"$FORMFEED"
ff_out="$(bash "$DETECT" "$FORMFEED")"
assert_contains "a form feed does not shift a finding's excerpt off its line" "$ff_out" "Finding excerpt: # used to buffer"

HTML_FIX="$TEST_TMPDIR/note.html"
printf '<p>x</p> <!-- used to render inline -->\n' >"$HTML_FIX"
html_out="$(bash "$DETECT" "$HTML_FIX")"
assert_contains "detect.sh reads an HTML comment's text" "$html_out" $'Finding shape: history-narration\n'

SHELL_FP="$TEST_TMPDIR/shell-fp.sh"
cat >"$SHELL_FP" <<'EOF'
#!/usr/bin/env bash
run_tool --pr 12 --dry-run
tool --used-to --no-longer --as-before --per-your-request
val=${var#0}
val2=${var#used to do X}
count=${#arr[@]}
trimmed=${path##*#see PR #45}
curl -sS https://github.com/o/r/pull/45
url=https://example.com/previously/used-to
cat <<'EOD'
# used to buffer writes; per your request
EOD
EOF
shell_fp_out="$(bash "$DETECT" "$SHELL_FP")"
assert_contains "shell CLI flags, parameter expansions, URLs, and heredocs produce 0 false positives" "$shell_fp_out" "T1=0 T2=0 T3=0"

SQL_LANG="$TEST_TMPDIR/query.sql"
cat >"$SQL_LANG" <<'EOF'
SELECT 'https://example.com/used to', '# per your request';
-- used to join on legacy_id
EOF
sql_out="$(bash "$DETECT" "$SQL_LANG")"
assert_contains "SQL -- comment is detected" "$sql_out" $'Finding shape: history-narration\n'
assert_contains "SQL string with # is not flagged" "$sql_out" "T1=1 T2=0 T3=0"

LUA_LANG="$TEST_TMPDIR/script.lua"
cat >"$LUA_LANG" <<'EOF'
local s = "https://example.com/used to"
-- as you asked, keep sorted
EOF
lua_out="$(bash "$DETECT" "$LUA_LANG")"
assert_contains "Lua -- comment is detected" "$lua_out" "Finding shape: conversational-antecedent"
assert_contains "Lua URL string is not flagged" "$lua_out" "T1=1 T2=0 T3=0"

CSS_LANG="$TEST_TMPDIR/styles.css"
cat >"$CSS_LANG" <<'EOF'
:root { --old-color: #fff; --used-to: 1px; }
/* used to be float-based */
EOF
css_out="$(bash "$DETECT" "$CSS_LANG")"
assert_contains "CSS block comment is detected" "$css_out" $'Finding shape: history-narration\n'
assert_contains "CSS custom properties and hex colors are not flagged" "$css_out" "T1=1 T2=0 T3=0"

JS_REGEX="$TEST_TMPDIR/regex.js"
cat >"$JS_REGEX" <<'EOF'
const re = /https?:\/\/used to/;
const url = `https://github.com/o/r/pull/45`;
EOF
js_regex_out="$(bash "$DETECT" "$JS_REGEX")"
assert_contains "JS regex and template URLs are not flagged" "$js_regex_out" "T1=0 T2=0 T3=0"

JS_TPL_EXPR="$TEST_TMPDIR/tpl-expr.js"
cat >"$JS_TPL_EXPR" <<'EOF'
const out = `prefix ${(() => {
  // used to be slow
  return 1;
})()}`;
EOF
js_tpl_out="$(bash "$DETECT" "$JS_TPL_EXPR")"
assert_contains "JS comment inside template expression is detected" "$js_tpl_out" $'Finding shape: history-narration\n'

RUST_RAW="$TEST_TMPDIR/raw.rs"
cat >"$RUST_RAW" <<'EOF'
let x = r#"a " b"#;
// used to be slow
let y = "ok";
EOF
rust_raw_out="$(bash "$DETECT" "$RUST_RAW")"
assert_contains "Rust comment after raw string with embedded quote is detected" "$rust_raw_out" $'Finding shape: history-narration\n'

YAML_APOS="$TEST_TMPDIR/workflow.yml"
cat >"$YAML_APOS" <<'EOF'
name: Don't deploy
# used to deploy nightly
on: push
env: {X: 'y'}
EOF
yaml_apos_out="$(bash "$DETECT" "$YAML_APOS")"
assert_contains "YAML plain-scalar apostrophe does not hide later comments" "$yaml_apos_out" $'Finding shape: history-narration\n'

nopyg_out="$(PYTHONPATH="$NO_PYG_PY" bash "$DETECT" "$SHELL_FP" "$SQL_LANG")"
assert_contains "lexer fallback without Pygments still detects SQL and skips shell FPs" "$nopyg_out" "Summary total: files=2 T1=1 T2=0 T3=0"

if python3 - "$SCRIPT_DIR/lib/comment_lexer.py" <<'PY'
import importlib.util, sys, time
spec = importlib.util.spec_from_file_location("comment_lexer", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
for name, rx, payload in [
    ("python-dquote", mod._PYTHON_RE, '"""' + r'\a' * 200),
    ("python-squote", mod._PYTHON_RE, "'''" + r'\a' * 200),
    ("toml-dquote", mod._TOML_RE, '"""' + r'\a' * 200),
    ("toml-squote", mod._TOML_RE, "'''" + "a'" * 200),
]:
    t0 = time.perf_counter()
    rx.search(payload)
    ms = (time.perf_counter() - t0) * 1000
    assert ms < 250.0, f"{name} took {ms:.2f}ms"
assert mod._PYTHON_RE.search('x = """a \\" # not a comment"""\n# real') is not None
PY
then
  pass "Python and TOML triple-quoted regexes avoid catastrophic backtracking"
else
  fail "Python and TOML triple-quoted regexes avoid catastrophic backtracking" "under 250ms" "exceeded 250ms or failed"
fi

if python3 -c 'import pygments' >/dev/null 2>&1; then
  reader_out="$(
    python3 - "$SCRIPT_DIR/lib/comment_lexer.py" <<'PY'
import importlib.util
import sys

spec = importlib.util.spec_from_file_location("comment_lexer", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
for name, text in (
    ("run_x.sh.tmpl", '{{ if ne .chezmoi.os "windows" -}}\n#!/bin/bash\nx=1 # a\n{{ end -}}\n'),
    ("dot_x.sh.tmpl", "{{ .a }}\nx=1\n# a\n"),
    ("a.py", "x = 1\r\n# a\r\ny = 2  # b\r\n"),
):
    print(name, *mod.extract_pygments_comments(name, text, text.count("\n") + 1))
PY
  )"
  CENSUS="$TEST_TMPDIR/census"
  mkdir "$CENSUS"
  printf 'x = 1\n# a note\n' >"$CENSUS/a.py"
  census() {
    bash "$SCRIPT_DIR/comment-census.sh" --layer pygments --json "$@" "$CENSUS"
  }
  values='import json, sys; report = json.load(sys.stdin); print(json.dumps([report["deduped"][key] for key in ("files", "lines", "comment_lines", "comment_bytes")] + [report.get("delta")]))'
  census >"$TEST_TMPDIR/baseline.json"
  assert_contains "comment-census.sh counts files, lines and comments" \
    "$(python3 -c "$values" <"$TEST_TMPDIR/baseline.json")" '[1, 2, 1, 8, null]'
  printf 'y = 2  # more\n' >>"$CENSUS/a.py"
  assert_contains "comment-census.sh reports the change from an earlier report" \
    "$(census --baseline "$TEST_TMPDIR/baseline.json" | python3 -c "$values")" \
    '[1, 3, 2, 14, {"approx_tokens": 1, "comment_bytes": 6, "comment_lines": 1}]'

  assert_contains "a template's shebang on its first rendered line is no comment" "$reader_out" "run_x.sh.tmpl {3: ' a'} set()"
  assert_contains "an ordinary comment in a template is read" "$reader_out" "dot_x.sh.tmpl {3: ' a'} {3}"
  assert_contains "CRLF text keeps its line numbers and leaves no carriage return" "$reader_out" "a.py {2: ' a', 3: ' b'} {2}"
else
  printf 'SKIP: no pygments -- the lexer cases for templates and CRLF text are skipped\n'
fi

if [[ "$FAILED" -eq 0 ]]; then
  printf '\nAll %d checks passed.\n' "$CASE_NUM"
  exit 0
fi
printf '\n%d/%d checks failed.\n' "$FAILED" "$CASE_NUM" >&2
exit 1
