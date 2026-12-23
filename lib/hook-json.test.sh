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

esc2=$(hook::json_escape $'a\001b\033c')
if [[ "$esc2" == "abc" ]]; then
  ok "json_escape: residual C0 bytes dropped, other bytes kept"
else
  fail "json_escape: wrong residual-C0 handling: $(printf '%q' "$esc2")"
fi
esc_to=""
hook::json_escape_to esc_to $'he said "hi" \\ path\nline2\ttab\rcr'
if [[ "$esc_to" == 'he said \"hi\" \\ path\nline2\ttab\rcr' ]]; then
  ok "json_escape_to: matches print form"
else
  fail "json_escape_to: got '$esc_to'"
fi

tr_shim="$(mktemp -d)" || exit 2
trap 'rm -rf "$tr_shim"' EXIT
if real_tr=$(type -P tr 2>/dev/null); then
  printf '#!/usr/bin/env bash\nprintf "tr\\n" >>%q\nexec %q "$@"\n' "$tr_shim/log" "$real_tr" >"$tr_shim/tr"
  chmod +x "$tr_shim/tr"
  PATH="$tr_shim:$PATH" hook::json_escape $'a\001b"c' >/dev/null
  if [[ -f "$tr_shim/log" ]]; then
    fail "json_escape spawned tr ($(wc -l <"$tr_shim/log") times)"
  else
    ok "json_escape: drops C0 in-shell, does not exec tr"
  fi
fi
rm -rf "$tr_shim"

corpus14b=(
  'plain'
  'he said "hi" \ path'
  $'tab\tnl\ncr\rbs\bff\f' # portability-ok: bash ANSI-C backspace byte, not a GNU grep word boundary
  $'esc\033one\001us\037del\177'
  'slash/and é😀 and -- dash'
  ''
)
for s in "${corpus14b[@]}"; do
  want=$(jq -cn --arg s "$s" '$s' | tr -d '\r')
  esc14b=""
  hook::json_escape_jq_to esc14b "$s"
  got14b="\"$esc14b\""
  if [[ "$got14b" == "$want" ]]; then
    ok "json_escape_jq_to: matches jq for $(printf '%q' "${s:0:24}")"
  else
    fail "json_escape_jq_to: bash=$got14b jq=$want"
  fi
done

compact_is() {
  local got=""
  if hook::json_compact_to got "$2" && [[ "$got" == "$3" ]]; then
    ok "json_compact_to: $1"
  else
    fail "json_compact_to ($1): got [$got] want [$3]"
  fi
}
compact_refuses() {
  local got=""
  if hook::json_compact_to got "$2"; then
    fail "json_compact_to ($1): accepted [$got], must fall back to jq"
  else
    ok "json_compact_to: $1 falls back"
  fi
}
pretty14c=$(jq -n --arg tool Bash --arg subject 'git commit -m "x"' --arg form '' '{tool:$tool,subject:$subject,form:$form,n:[1,2,{a:null,b:true}],e:{},f:[]}')
compact_is "pretty jq -n object" "$pretty14c" "$(jq -c . <<<"$pretty14c" | tr -d '\r')"
compact_is "compact jq -c object is unchanged" '{"tool":"Write","file":"a b.py","findings":["x: [1] {2}"]}' '{"tool":"Write","file":"a b.py","findings":["x: [1] {2}"]}'
compact_is "escaped quotes and backslashes kept verbatim" '{ "p": "C:\\repo\\a \"q\"" }' '{"p":"C:\\repo\\a \"q\""}'
compact_is "empty object" '{}' '{}'
compact_is "integer literals verbatim" '{ "n": -15, "m": 0, "k": 123456789012345 }' '{"n":-15,"m":0,"k":123456789012345}'
compact_refuses "fraction" '{"k":1.0}'
compact_refuses "exponent" '{"n":-1.5e3}'
compact_refuses "16-digit integer" '{"big":1234567890123456}'
compact_refuses "unicode escape" '{"a":"\u00e9"}'
compact_refuses "escaped slash" '{"a":"x\/y"}'
compact_refuses "raw control byte" "$(printf '{"a":"x\001y"}')"
compact_refuses "array root" '[1,2]'
compact_refuses "trailing comma" '{"a":1,}'
compact_refuses "bad literal" '{"a":tru}'     # spellchecker:disable-line
compact_refuses "split literal" '{"a":tr ue}' # spellchecker:disable-line
compact_refuses "unterminated string" '{"a":"x}'
compact_refuses "invalid escape" '{"a":"x\qy"}'
compact_refuses "trailing backslash escape" '{"a":"x\\\"}'
compact_refuses "bad \\u hex digits" '{"a":"\uZZZZ"}'
compact_is "nested containers" '{"a":[1,"s",{"b":[]},[[]]],"c":{"d":{}}}' '{"a":[1,"s",{"b":[]},[[]]],"c":{"d":{}}}'
compact_refuses "two scalars" '{"a":1 2}'
compact_refuses "key without colon" '{"a" "b"}'
compact_refuses "array trailing comma" '{"a":[1,]}'
compact_refuses "array leading comma" '{"a":[,1]}'
compact_refuses "two objects in value" '{"a":{"b":1}{"c":2}}'
compact_refuses "number key" '{1:2}'
compact_refuses "extra close" '{"a":1}}'
compact_refuses "colon in array" '{"a":[1:2]}'
compact_refuses "chained colon" '{"a":"b":"c"}'
compact_refuses "member without value" '{"a":1,"b"}'
compact_refuses "mismatched close" '{"a":[1}]'
compact_refuses "two roots" '{"a":1}{"b":2}'
compact_refuses "root member list" '1,"x":1'
compact_refuses "root closes early" '1},{'
big14c=$(printf '0,%.0s' {1..5000})
compact_refuses "structure past grammar cap" "{\"a\":[${big14c}0]}"

fast_is_jq() {
  local got="" rc=0 want
  hook::_fast_file_path_to got "$2" || rc=$?
  want=$(printf '%s' "$2" | jq -r '(.tool_input.file_path // empty) | gsub("\r";"")' 2>/dev/null)
  case "$rc" in
    0) if [[ "$got" == "$want" ]]; then ok "fast file_path: $1 (proven)"; else fail "fast file_path ($1): got [$got] jq [$want]"; fi ;;
    1) if [[ -z "$want" ]]; then ok "fast file_path: $1 (proven absent)"; else fail "fast file_path ($1): said absent, jq says [$want]"; fi ;;
    2) ok "fast file_path: $1 (falls back to jq)" ;;
    *) fail "fast file_path ($1): rc=$rc" ;;
  esac
}
fast_is_jq "Write payload" '{"session_id":"s","tool_name":"Write","tool_input":{"file_path":"src/app.py","content":"x = {\"a\": [1,2]}\n"},"tool_response":{"filePath":"src/app.py","success":true}}'
fast_is_jq "Edit payload with escapes" '{"tool_input":{"file_path":"C:\\repo\\a \"b\".md","old_string":"a\nb","new_string":"","replace_all":false}}'
fast_is_jq "pretty-printed payload" "$(jq -n '{tool_input:{file_path:"docs/x.md"}}')"
fast_is_jq "ASCII unicode escape" '{"tool_input":{"file_path":"\u0041.md"}}'
fast_is_jq "trailing CR and newline stripped" '{"tool_input":{"file_path":"x.md\r\n"}}'
fast_is_jq "keys spelled with unicode escapes" '{"tool\u005finput":{"file\u005fpath":"esc.md"}}'
fast_is_jq "non-ASCII value" '{"tool_input":{"file_path":"é/日本.md"}}'
fast_is_jq "empty value" '{"tool_input":{"file_path":""}}'
fast_is_jq "top-level file_path only" '{"file_path":"top.md","tool_input":{"content":"y"}}'
fast_is_jq "tool_input nested" '{"outer":{"tool_input":{"file_path":"deep.md"}}}'
fast_is_jq "file_path as string value" '{"tool_input":{"content":"x"},"y":"file_path"}'
fast_is_jq "no file_path (Bash payload)" '{"tool_name":"Bash","tool_input":{"command":"ls"}}'
fast_is_jq "two file_path keys" '{"file_path":"top.md","tool_input":{"file_path":"in.md"}}'
fast_is_jq "nested object inside tool_input" '{"tool_input":{"file_path":"in.md","meta":{"a":1}}}'
fast_is_jq "non-string value" '{"tool_input":{"file_path":123}}'
fast_is_jq "non-ASCII unicode escape" '{"tool_input":{"file_path":"\u00e9.md"}}'
fast_is_jq "truncated payload" '{"tool_input":{"file_path":"in.md"},"tool_response":{"filePath'
fast_is_jq "array root" '[{"tool_input":{"file_path":"arr.md"}}]'
fast_is_jq "invalid escape elsewhere" '{"tool_input":{"file_path":"in.md"},"z":"a\qb"}'
fast_is_jq "bad \\u hex elsewhere" '{"tool_input":{"file_path":"in.md"},"z":"\uZZZZ"}'
fast_is_jq "raw C1 chars" $'{"tool_input":{"file_path":"c1\xc2\x85x.md","content":"\xc2\x9f"}}'
fast_is_jq "emoji and space" '{"tool_input":{"file_path":"😀/a b.md","content":"🎉"}}'

printf -v pad12g 'y%.0s' $(seq 1 70000)
big12g="{\"tool_input\":{\"file_path\":\"big.md\",\"content\":\"$pad12g\"}}"
rc12g=0
got12g=""
hook::_fast_file_path_to got12g "$big12g" || rc12g=$?
if ((${#big12g} > 65536)) && [[ "$rc12g" -eq 2 ]]; then ok "fast file_path: >64KB falls back"; else fail "fast file_path: >64KB rc=$rc12g"; fi
printf -v pad12g 'y%.0s' $(seq 1 60000)
big12g="{\"tool_input\":{\"file_path\":\"big.md\",\"content\":\"$pad12g\"}}"
rc12g=0
hook::_fast_file_path_to got12g "$big12g" || rc12g=$?
if ((${#big12g} <= 65536)) && [[ "$rc12g" -eq 0 && "$got12g" == "big.md" ]]; then ok "fast file_path: <=64KB proven"; else fail "fast file_path: <=64KB rc=$rc12g"; fi

lc12g2_check() {
  local label="$1" before_len mb='é日' lc_rc=0
  shift
  before_len=${#mb}
  "$@" >/dev/null 2>&1 || lc_rc=$?
  if ((lc_rc == 127)); then
    fail "C locale check $label: command not run"
  elif [[ "${#mb}" == "$before_len" ]]; then
    ok "C locale restored after $label (rc $lc_rc)"
  else
    fail "C locale leaked after $label: $before_len -> ${#mb}"
  fi
}
lc12g2_ok='{"tool_name":"Edit","tool_input":{"file_path":"a.md","new_string":"é"}}'
lc12g2_bad='{"tool_input":{"file_path":"a.md"},"z":"a\qb"}'
# shellcheck disable=SC2034  # passed by variable name to hook::_fast_file_path_to
got12g2=""
lc12g2_run() {
  lc12g2_check "_fast_file_path_to (proven)" hook::_fast_file_path_to got12g2 "$lc12g2_ok"
  lc12g2_check "_fast_file_path_to (not proven)" hook::_fast_file_path_to got12g2 "$lc12g2_bad"
  if hook::_fast_fields_supported; then
    lc12g2_check "_fast_fields (proven)" hook::_fast_fields "$lc12g2_ok" '.tool_name'
    lc12g2_check "_fast_fields (not proven)" hook::_fast_fields "$lc12g2_bad" '.tool_name'
  fi
  lc12g2_check "json_compact_to" hook::json_compact_to got12g2 '{"a":"é"}'
  lc12g2_check "_json_object_proven" hook::_json_object_proven "$lc12g2_ok"
}
(
  unset LC_ALL
  lc12g2_run
  if [[ -z "${LC_ALL+x}" ]]; then ok "C locale: unset LC_ALL stays unset"; else fail "C locale: LC_ALL left set"; fi
)
(
  # shellcheck disable=SC2030
  export LC_ALL=C.UTF-8
  lc12g2_run
  if [[ "${LC_ALL:-}" == C.UTF-8 && "$(declare -p LC_ALL)" == 'declare -x LC_ALL='* ]]; then
    ok "C locale: exported LC_ALL keeps value and export flag"
  else
    fail "C locale: LC_ALL came back as [$(declare -p LC_ALL 2>&1)]"
  fi
)

FF_FILTERS=('.tool_input.command' '.tool_name' '.cwd' '.tool_input.file_path' '.tool_input.content' '.hook_event_name')
fast_fields_is_jq() {
  local desc="$1" payload="$2" rc=0 src=0 i same=1
  local -a fast=() slow=()
  hook::_fast_fields "$payload" "${FF_FILTERS[@]}" || rc=$?
  if ((rc == 2)); then
    ok "fast fields: $desc (falls back to jq)"
    return
  fi
  if ((rc != 0)); then
    fail "fast fields ($desc): rc=$rc"
    return
  fi
  fast=("${HOOK_JQ_FIELDS[@]}")
  local fnul=$HOOK_JQ_FIELDS_NUL
  mapfile -d '' slow < <(
    # shellcheck disable=SC2329  # subshell-local stub invoked by hook::jq_fields_uncached
    hook::_fast_fields() { return 2; }
    hook::jq_fields_uncached "$payload" "${FF_FILTERS[@]}" || exit $?
    printf '%s\0' "$HOOK_JQ_FIELDS_NUL" "${HOOK_JQ_FIELDS[@]}"
  ) || src=$?
  if ((src != 0)); then
    fail "fast fields ($desc): jq path returned $src"
    return
  fi
  [[ "${slow[0]}" == "$fnul" ]] || same=0
  ((${#slow[@]} - 1 == ${#fast[@]})) || same=0
  for ((i = 0; i < ${#fast[@]}; i++)); do
    [[ "${fast[i]}" == "${slow[i + 1]-}" ]] || same=0
  done
  if ((same)); then
    ok "fast fields: $desc (proven)"
  else
    fail "fast fields ($desc): fast != jq"
  fi
}
fast_fields_is_jq "Bash payload" '{"session_id":"s","cwd":"C:\\code\\proj","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"true","description":"probe"}}'
# shellcheck disable=SC2016  # $_ is PowerShell syntax inside JSON fixture
fast_fields_is_jq "PowerShell payload with braces and backslashes" '{"tool_name":"PowerShell","cwd":"C:\\Dev","tool_input":{"command":"Get-ChildItem C:\\Dev | Where-Object { $_.Name -like \"*x*\" }"}}'
fast_fields_is_jq "escapes in command" '{"tool_name":"Bash","tool_input":{"command":"git commit -m \"a\\nb\" && echo \"\\t\"\\\\x"}}'
fast_fields_is_jq "CR stripped" '{"tool_name":"Bash","tool_input":{"command":"a\r\nb"}}'
fast_fields_is_jq "number and boolean siblings" '{"tool_name":"Bash","tool_input":{"command":"ls","timeout":600000,"run_in_background":true}}'
fast_fields_is_jq "empty tool_input" '{"tool_name":"Bash","tool_input":{}}'
fast_fields_is_jq "no tool_input" '{"tool_name":"Bash"}'
fast_fields_is_jq "null tool_input" '{"tool_name":"Bash","tool_input":null}'
fast_fields_is_jq "null command" '{"tool_name":"Bash","tool_input":{"command":null}}'
fast_fields_is_jq "empty command" '{"tool_name":"Bash","tool_input":{"command":""}}'
fast_fields_is_jq "Write payload" '{"tool_name":"Write","tool_input":{"file_path":"C:\\repo\\a.md","content":"line1\nline2 {\"x\":[1]}"}}'
fast_fields_is_jq "pretty-printed payload" "$(jq -n '{tool_name:"Bash",cwd:"/x",tool_input:{command:"git status"}}')"
fast_fields_is_jq "unicode-escaped keys" '{"tool\u005fname":"Bash","tool_input":{"comm\u0061nd":"x"}}'
fast_fields_is_jq "non-ASCII value" '{"tool_name":"Bash","tool_input":{"command":"echo é 日本"}}'
fast_fields_is_jq "tool_input string" '{"tool_name":"Bash","tool_input":"x"}'
fast_fields_is_jq "nested object inside tool_input" '{"tool_name":"Bash","tool_input":{"command":"ls","meta":{"a":1}}}'
fast_fields_is_jq "key as value" '{"tool_name":"command","tool_input":{"command":"ls"}}'
fast_fields_is_jq "duplicate key" '{"tool_name":"Bash","tool_input":{"command":"a","command":"b"}}'
fast_fields_is_jq "same key root and inside" '{"command":"root","tool_name":"Bash","tool_input":{"command":"in"}}'
fast_fields_is_jq "non-ASCII unicode escape" '{"tool_name":"Bash","tool_input":{"command":"\u00e9"}}'
fast_fields_is_jq "NUL escape" '{"tool_name":"Bash","tool_input":{"command":"a\u0000b"}}'
fast_fields_is_jq "number tool_name" '{"tool_name":5,"tool_input":{"command":"x"}}'
fast_fields_is_jq "false command" '{"tool_name":"Bash","tool_input":{"command":false}}'
fast_fields_is_jq "truncated payload" '{"tool_name":"Bash","tool_input":{"command":"x"'
fast_fields_is_jq "array root" '[{"tool_name":"Bash"}]'
for ff_case in '{"tool_name":"Bash","tool_input":{"command":"a\u0000b"}}' \
  '{"tool_name":"Bash","tool_input":{"command":"a","command":"b"}}' \
  '{"tool_name":"Bash","tool_input":{"command":7}}' \
  '{"tool_name":"Bash","tool_input":"x"}'; do
  ff_rc=0
  hook::_fast_fields "$ff_case" '.tool_input.command' || ff_rc=$?
  if ((ff_rc == 2)); then ok "fast fields fallback: ${ff_case:19:40}"; else fail "fast fields fallback rc=$ff_rc"; fi
done
ff_rc=0
hook::_fast_fields '{"tool_input":{"files":[1,2]}}' '.tool_input.files | length' || ff_rc=$?
if ((ff_rc == 2)); then ok "fast fields: non-path filter falls back"; else fail "fast fields: non-path filter rc=$ff_rc"; fi
hook::_fast_fields '{"tool_name":"Bash","tool_input":{"command":"ls"}}' '.cwd' '.tool_input.file_path' '.tool_input.command'
if [[ "${HOOK_JQ_FIELDS[0]}" == "" && "${HOOK_JQ_FIELDS[1]}" == "" && "${HOOK_JQ_FIELDS[2]}" == "ls" ]]; then
  ok "fast fields: absent keys proven empty beside present one"
else
  fail "fast fields: absent keys"
fi

ff_pair_check() {
  local desc="$1" payload="$2" filter="$3" want="$4" rc=0 src=0 slow
  hook::_fast_fields "$payload" "$filter" || rc=$?
  if ((rc != 0)); then
    fail "$desc: fast rc=$rc"
    return
  fi
  slow=$(
    # shellcheck disable=SC2329  # subshell-local stub invoked by hook::jq_fields_uncached
    hook::_fast_fields() { return 2; }
    hook::jq_fields_uncached "$payload" "$filter" || exit $?
    printf '%s' "${HOOK_JQ_FIELDS[0]}"
  ) || src=$?
  if ((src != 0)); then
    fail "$desc: jq rc=$src"
    return
  fi
  if [[ "${HOOK_JQ_FIELDS[0]}" == "$want" && "$slow" == "$want" ]]; then ok "$desc"; else fail "$desc: fast=[${HOOK_JQ_FIELDS[0]}] jq=[$slow]"; fi
}
ff_long="" ff_gone=""
for ((ff_i = 0; ff_i < 70; ff_i++)); do ff_long+=k ff_gone+=z; done
ff_pair_check "fast fields: >60-char key present" "{\"$ff_long\":\"present\",\"tool_name\":\"Bash\"}" ".$ff_long" "present"
ff_pair_check "fast fields: >60-char key absent" "{\"$ff_long\":\"present\",\"tool_name\":\"Bash\"}" ".$ff_gone" ""
ff_esc="" ff_name=hook_event_name
for ((ff_i = 0; ff_i < ${#ff_name}; ff_i++)); do
  printf -v ff_ch '\\u%04x' "'${ff_name:ff_i:1}"
  ff_esc+=$ff_ch
done
ff_pair_check "fast fields: key spelled with \\u escapes" "{\"$ff_esc\":\"PreToolUse\",\"tool_name\":\"Bash\"}" ".$ff_name" "PreToolUse"
ff_ra='.tool_input.replace_all // false | tostring'
ff_pair_check "fast fields: // false | tostring on false" '{"tool_input":{"replace_all":false}}' "$ff_ra" "false"
ff_pair_check "fast fields: // false | tostring on true" '{"tool_input":{"replace_all":true}}' "$ff_ra" "true"
ff_pair_check "fast fields: // false | tostring on absent key" '{"tool_input":{"new_string":"x"}}' "$ff_ra" "false"
ff_pair_check "fast fields: // false | tostring on null parent" '{"tool_input":null}' "$ff_ra" "false"
ff_pair_check "fast fields: // false | tostring on empty string" '{"tool_input":{"replace_all":""}}' "$ff_ra" ""
ff_pair_check "fast fields: // false | tostring at root" '{"replace_all":true}' '.replace_all // false | tostring' "true"
ff_rc=0
hook::_fast_fields '{"tool_input":{"replace_all":1}}' "$ff_ra" || ff_rc=$?
if ((ff_rc == 2)); then ok "fast fields: // false | tostring on number falls back"; else fail "fast fields number rc=$ff_rc"; fi
ff_rc=0
hook::_fast_fields '{"tool_input":{"replace_all":true}}' '.tool_input.replace_all' || ff_rc=$?
if ((ff_rc == 2)); then ok "fast fields: bare boolean read falls back"; else fail "fast fields bare bool rc=$ff_rc"; fi

ff_floor_payload='{"session_id":"s","cwd":"/x","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"true","file_path":"/a b","content":"c\nd"}}'
ff_floor=()
mapfile -d '' ff_floor < <(
  # shellcheck disable=SC2329  # subshell-local stubs invoked by hook::jq_fields
  hook::_fast_fields_supported() { return 1; }
  # shellcheck disable=SC2329
  hook::_fast_fields() {
    printf 'FAST-PATH-RAN-BELOW-FLOOR\0'
    builtin exit 99
  }
  hook::jq_fields "$ff_floor_payload" "${FF_FILTERS[@]}" || exit $?
  printf '%s\0' "$HOOK_JQ_FIELDS_NUL" "${HOOK_JQ_FIELDS[@]}"
)
hook::jq_fields "$ff_floor_payload" "${FF_FILTERS[@]}"
ff_same=1
((${#ff_floor[@]} == ${#FF_FILTERS[@]} + 1)) || ff_same=0
[[ "${ff_floor[0]-}" == "$HOOK_JQ_FIELDS_NUL" ]] || ff_same=0
for ((ff_i = 0; ff_i < ${#HOOK_JQ_FIELDS[@]}; ff_i++)); do [[ "${ff_floor[ff_i + 1]-}" == "${HOOK_JQ_FIELDS[ff_i]}" ]] || ff_same=0; done
if ((ff_same)); then ok "jq_fields: below floor skips fast path and answers identically"; else fail "jq_fields below floor"; fi

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
((FAIL == 0))
