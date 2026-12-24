# shellcheck shell=bash

SUITE_REFERENCES_LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
SUITE_REFERENCES_AWK="$SUITE_REFERENCES_LIB/suite-references.awk"
JS_SPECIFIER_AWK="$SUITE_REFERENCES_LIB/js-specifier.awk"

suite_references::code_specs_into() {
  local -n _sr_specs="$1"
  _sr_specs=('*.sh' '*.bash' '*.js' '*.mjs' '*.cjs' '*.ts' '*.tsx' '*.mts' '*.cts' '*.py' '*.ps1' '*.psm1')
}

suite_references::with_js_specifiers() {
  local js_specifier
  js_specifier="$(<"$JS_SPECIFIER_AWK")" || return 1
  awk "$js_specifier"'
    { print; specifier = js_specifier($0) }
    specifier != "" { print specifier }'
}

suite_references::_index_lines() {
  local work="$1" rc=0
  shift
  : >"$work/index-names"
  : >"$work/index-stems"
  awk -v namesf="$work/index-names" -v stemsf="$work/index-stems" -v plainf="$1" '
    function dir_of(p) { sub(/[^\/]*$/, "", p); return p }
    function base_of(p) { sub(/.*\//, "", p); return p }
    function pkg_of(p) { p = dir_of(p); sub(/\/$/, "", p); return base_of(p) }
    function stem(b) { if (b ~ /\.py$/ && length(b) > 3) print substr(b, 1, length(b) - 3) > stemsf }
    function target(p, b) { print b > namesf; stem(b); if (b == "__init__.py" && pkg_of(p) != "") print pkg_of(p) > stemsf }
    $0 == "" { next }
    { b = base_of($0) }
    FILENAME == plainf { stem(b); if (b == "__init__.py") target($0, b); next }
    { target($0, b) }' "$1" "$2" || return 1
  if [[ "$3" == /dev/null ]]; then
    INDEX_ALL=/dev/null
  else
    INDEX_ALL="$work/index-all"
    LC_ALL=C grep -aF -f "$work/index-names" "$3" >"$INDEX_ALL" || rc=$?
    ((rc < 2)) || return 1
  fi
  rc=0
  if [[ "$4" == /dev/null ]]; then
    INDEX_IMP=/dev/null
  else
    INDEX_IMP="$work/index-imp"
    LC_ALL=C grep -aF -f "$work/index-stems" "$4" >"$INDEX_IMP" || rc=$?
    ((rc < 2)) || return 1
  fi
}

suite_references::find() {
  local work="$1"
  shift
  suite_references::_index_lines "$work" "$1" "$2" "$5" "$6" || return 1
  awk -v plainf="$1" -v resf="$2" -v allf="$INDEX_ALL" -v impf="$INDEX_IMP" -v blockf="$work/generated-blocks" \
    -f "$JS_SPECIFIER_AWK" -f "$SUITE_REFERENCES_AWK" "$1" "$2" "$INDEX_ALL" "$INDEX_IMP" "$work/generated-blocks" "$3" >"$4"
}
