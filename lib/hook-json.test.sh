#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=hook-json.sh
source "$LIB_DIR/hook-json.sh"

PASS=0
FAIL=0
ok() {
  PASS=$((PASS + 1))
  printf 'ok: %s\n' "$1"
}
fail() {
  FAIL=$((FAIL + 1))
  printf 'FAIL: %s\n' "$*" >&2
}

got=$(hook::json_escape $'a"b\\c\nd\te')
if [[ "$got" == 'a\"b\\c\nd\te' ]]; then ok "json_escape escapes quotes, backslashes, newlines, tabs"; else fail "json_escape: $got"; fi

jq_esc="" obj="" unesc="" comp="" ffp=""
hook::json_escape_jq_to jq_esc $'x\by\fz'                                                                                    # portability-ok: bash ANSI-C backspace byte, not a GNU grep word boundary
if [[ "$jq_esc" == 'x\by\fz' ]]; then ok "json_escape_jq_to escapes \\b and \\f"; else fail "json_escape_jq_to: $jq_esc"; fi # portability-ok: JSON \b escape string, not a GNU grep word boundary

hook::json_str_object_to obj "a" "1" "b" $'x\ny'
if [[ "$obj" == '{"a":"1","b":"x\ny"}' ]]; then ok "json_str_object_to builds compact JSON object"; else fail "json_str_object_to: $obj"; fi

hook::json_unescape_to unesc 'hi\n\"there\"\\end'
if [[ "$unesc" == $'hi\n"there"\\end' ]]; then ok "json_unescape_to decodes escapes"; else fail "json_unescape_to: $unesc"; fi

hook::json_compact_to comp '{ "k" : "v" , "n" : 1 }'
if [[ "$comp" == '{"k":"v","n":1}' ]]; then ok "json_compact_to compacts valid object"; else fail "json_compact_to: $comp"; fi

if hook::json_compact_to bad '{bad}' 2>/dev/null; then
  fail "json_compact_to rejected invalid JSON"
else
  ok "json_compact_to rejects invalid JSON"
fi

if hook::_json_object_proven '{"a":[1,true,null]}' && ! hook::_json_object_proven '[1,2]'; then
  ok "_json_object_proven distinguishes objects from arrays"
else
  fail "_json_object_proven failed"
fi

hook::_fast_file_path_to ffp '{"tool_name":"Write","tool_input":{"file_path":"/tmp/a\\c.sh"}}'
if [[ "$ffp" == '/tmp/a\c.sh' ]]; then ok "_fast_file_path_to extracts tool_input.file_path"; else fail "_fast_file_path_to: $ffp"; fi

if command -v jq >/dev/null 2>&1; then
  hook::jq_fields '{"tool_name":"Edit","tool_input":{"file_path":"foo.sh"}}' '.tool_name' '.tool_input.file_path'
  if [[ "${HOOK_JQ_FIELDS[0]}" == "Edit" && "${HOOK_JQ_FIELDS[1]}" == "foo.sh" && "$HOOK_JQ_FIELDS_NUL" == "0" ]]; then
    ok "jq_fields extracts multiple fields"
  else
    fail "jq_fields: ${HOOK_JQ_FIELDS[*]}"
  fi
  if hook::json_complete '{"ok":true}' && ! hook::json_complete '{"ok":'; then
    ok "json_complete checks JSON completeness"
  else
    fail "json_complete failed"
  fi
fi

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
((FAIL == 0))
