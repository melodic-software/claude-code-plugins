#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/datamuse.sh"

unset LIMIT DATAMUSE_API_KEY

FAILED=0
CASE_NUM=0
pass() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'PASS: [%d] %s\n' "$CASE_NUM" "$1"
}
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'FAIL: [%d] %s - expected %q got %q\n' "$CASE_NUM" "$1" "$2" "$3" >&2
  FAILED=$((FAILED + 1))
}
assert_eq() { if [[ "$3" == "$2" ]]; then pass "$1"; else fail "$1" "$2" "$3"; fi; }
assert_contains() { if [[ "$2" == *"$3"* ]]; then pass "$1"; else fail "$1" "contains: $3" "$2"; fi; }
assert_not_contains() { if [[ "$2" != *"$3"* ]]; then pass "$1"; else fail "$1" "absent: $3" "$2"; fi; }

if [[ ! -f "$SCRIPT" ]]; then
  printf 'FAIL: datamuse.sh not found at %s\n' "$SCRIPT" >&2
  exit 1
fi
if ! command -v jq >/dev/null 2>&1; then
  printf 'FAIL: jq is required to test datamuse.sh (the script itself depends on it)\n' >&2
  exit 1
fi

TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

STUB_BIN="$TEST_TMPDIR/stub-bin"
STUB_DATA="$TEST_TMPDIR/stub-data"
REQUEST_LOG="$STUB_DATA/requests.log"
STDOUT_FILE="$TEST_TMPDIR/stdout"
STDERR_FILE="$TEST_TMPDIR/stderr"
mkdir -p "$STUB_BIN"

cat >"$STUB_BIN/curl" <<'STUB'
#!/usr/bin/env bash
url=""
for arg in "$@"; do
  case "$arg" in
    http*) url="$arg" ;;
    *) ;;
  esac
done
printf '%s\n' "$*" >>"$DATAMUSE_STUB_DATA/requests.log"
if [[ "${DATAMUSE_STUB_EXIT:-0}" -ne 0 ]]; then
  printf 'curl: (%s) stubbed transport failure\n' "$DATAMUSE_STUB_EXIT" >&2
  exit "$DATAMUSE_STUB_EXIT"
fi
body="$DATAMUSE_STUB_DATA/default.json"
case "$url" in
  *rel_nry=*)
    if [[ -f "$DATAMUSE_STUB_DATA/near.json" ]]; then body="$DATAMUSE_STUB_DATA/near.json"; fi
    ;;
  *rel_cns=*)
    if [[ -f "$DATAMUSE_STUB_DATA/cons.json" ]]; then body="$DATAMUSE_STUB_DATA/cons.json"; fi
    ;;
  *) ;;
esac
cat "$body"
STUB
chmod +x "$STUB_BIN/curl"

cat >"$STUB_BIN/date" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$DATAMUSE_STUB_TODAY"
STUB
chmod +x "$STUB_BIN/date"

if ! grep -q "^$STUB_BIN/curl$" < <(PATH="$STUB_BIN:$PATH" command -v curl); then
  printf 'FAIL: the curl stub does not shadow the real curl; the suite would hit the network\n' >&2
  exit 1
fi

STUB_EXIT=0
STUB_TODAY=20261213
API_KEY=""
KEY_SET=0

reset_stub() {
  rm -rf "$STUB_DATA"
  mkdir -p "$STUB_DATA"
  : >"$REQUEST_LOG"
  STUB_EXIT=0
  STUB_TODAY=20261213
  API_KEY=""
  KEY_SET=0
  printf '%s' "${1:-[]}" >"$STUB_DATA/default.json"
}

set_key() {
  API_KEY="$1"
  KEY_SET=1
}

set_body() { printf '%s' "$2" >"$STUB_DATA/$1.json"; }

RC=0
OUT=""
ERR=""

run_datamuse_with() {
  local extra="$1"
  shift
  RC=0
  local -a env_args=(
    "PATH=$STUB_BIN:$PATH"
    "DATAMUSE_STUB_DATA=$STUB_DATA"
    "DATAMUSE_STUB_EXIT=$STUB_EXIT"
    "DATAMUSE_STUB_TODAY=$STUB_TODAY"
  )
  if [[ -n "$extra" ]]; then env_args+=("$extra"); fi
  if [[ $KEY_SET -eq 1 ]]; then env_args+=("DATAMUSE_API_KEY=$API_KEY"); fi
  env "${env_args[@]}" bash "$SCRIPT" "$@" >"$STDOUT_FILE" 2>"$STDERR_FILE" || RC=$?
  OUT="$(cat "$STDOUT_FILE")"
  ERR="$(cat "$STDERR_FILE")"
}

run_datamuse() { run_datamuse_with "" "$@"; }

run_datamuse_limit() {
  local limit="$1"
  shift
  run_datamuse_with "LIMIT=$limit" "$@"
}

requests() { cat "$REQUEST_LOG"; }
request_count() { grep -c . "$REQUEST_LOG"; }
stderr_lines() { grep -c . "$STDERR_FILE"; }
requests_matching() { grep -c -F -e "$1" "$REQUEST_LOG"; }
row() { sed -n "${1}p" "$STDOUT_FILE"; }
row_count() { grep -c . "$STDOUT_FILE"; }
malformed_rows() { awk -F'\t' 'NF != 4 { n++ } END { print n + 0 }' "$STDOUT_FILE"; }

TAB=$'\t'

reset_stub
run_datamuse
assert_eq "no arguments -> exit 1" "1" "$RC"
assert_contains "no arguments prints the usage banner" "$ERR" "datamuse.sh rhyme"
assert_contains "usage banner names the API" "$ERR" "https://www.datamuse.com/api/"
assert_contains "usage banner reaches the last mode listed" "$ERR" "datamuse.sh family"
assert_contains "usage banner documents the LIMIT override" "$ERR" "LIMIT=<n>"
assert_contains "usage banner reaches the Examples block" "$ERR" "datamuse.sh rhyme lonely"
assert_contains "usage banner includes the LIMIT=50 example" "$ERR" "LIMIT=50 datamuse.sh near grief"
assert_eq "no arguments issues no request" "0" "$(request_count)"
assert_eq "no arguments writes nothing to stdout" "" "$OUT"

reset_stub
run_datamuse --help
assert_eq "--help -> exit 0" "0" "$RC"
assert_contains "--help reaches the Examples block" "$ERR" "datamuse.sh rhyme lonely"
assert_eq "--help issues no request" "0" "$(request_count)"
assert_eq "--help writes nothing to stdout" "" "$OUT"

reset_stub
run_datamuse rhyme
assert_eq "mode without a word -> exit 1" "1" "$RC"
assert_contains "mode without a word prints the usage banner" "$ERR" "datamuse.sh rhyme"
assert_eq "mode without a word issues no request" "0" "$(request_count)"

reset_stub
run_datamuse rhyme ""
assert_eq "mode with an empty word -> exit 1" "1" "$RC"
assert_eq "empty word issues no request" "0" "$(request_count)"

reset_stub
run_datamuse bogus lonely
assert_eq "unknown mode -> exit 1" "1" "$RC"
assert_contains "unknown mode names the mode" "$ERR" "unknown mode: bogus"
assert_contains "unknown mode also prints the usage banner" "$ERR" "datamuse.sh rhyme"
assert_eq "unknown mode issues no request" "0" "$(request_count)"

reset_stub
STUB_TODAY=20270201
run_datamuse bogus lonely
assert_eq "unknown mode stays exit 1 when the key is missing" "1" "$RC"

reset_stub
run_datamuse_limit "5&max=1000" rhyme lonely
assert_eq "a non-numeric LIMIT -> exit 1" "1" "$RC"
assert_eq "a non-numeric LIMIT issues no request" "0" "$(request_count)"

RHYME_JSON='[
  {"word":"only","score":1097,"numSyllables":2,"tags":["adv","adj"]},
  {"word":"solely","score":1074,"numSyllables":2,"tags":["adv"]},
  {"word":"slowly"}
]'

reset_stub "$RHYME_JSON"
run_datamuse rhyme lonely
assert_eq "rhyme -> exit 0" "0" "$RC"
assert_eq "one row per result" "3" "$(row_count)"
assert_eq "every row has four tab-separated fields" "0" "$(malformed_rows)"
assert_eq "row 1 carries word, score, syllables, comma-joined tags" \
  "only${TAB}1097${TAB}2${TAB}adv,adj" "$(row 1)"
assert_eq "row 2 keeps a single tag unjoined" \
  "solely${TAB}1074${TAB}2${TAB}adv" "$(row 2)"
assert_eq "a sparse entry defaults score and syllables to 0 and tags to empty" \
  "slowly${TAB}0${TAB}0${TAB}" "$(row 3)"
assert_not_contains "no JSON null leaks into the TSV" "$OUT" "null"
assert_eq "one request per invocation" "1" "$(request_count)"
assert_eq "curl is invoked with -fsS so HTTP errors fail" "1" "$(requests_matching '-fsS')"
assert_contains "the rhyme relation is requested" "$(requests)" "rel_rhy=lonely"
assert_contains "metadata flag md=s is requested" "$(requests)" "md=s"
assert_contains "the default limit is 25" "$(requests)" "max=25"
assert_contains "the request targets the Datamuse words endpoint" \
  "$(requests)" "https://api.datamuse.com/words?"

reset_stub '[{"word":"beta","score":10,"numSyllables":2,"tags":["n"]},{"word":"alpha","score":900,"numSyllables":2,"tags":["n"]}]'
run_datamuse near lonely
assert_eq "API order is preserved, not re-sorted" "beta" "$(row 1 | cut -f1)"
assert_eq "and the second row is the higher-scoring one" "alpha" "$(row 2 | cut -f1)"

MODE_QUERIES=(
  "rhyme rel_rhy"
  "near rel_nry"
  "cons rel_cns"
  "syn rel_syn"
  "ant rel_ant"
  "trg rel_trg"
  "jja rel_jja"
  "jjb rel_jjb"
  "means ml"
  "sounds sl"
  "pattern sp"
)
for pair in "${MODE_QUERIES[@]}"; do
  read -r mode key <<<"$pair"
  reset_stub "$RHYME_JSON"
  run_datamuse "$mode" winter
  assert_eq "$mode -> exit 0" "0" "$RC"
  assert_contains "$mode requests $key" "$(requests)" "$key=winter"
done

reset_stub "$RHYME_JSON"
run_datamuse_limit 50 near grief
assert_eq "LIMIT override -> exit 0" "0" "$RC"
assert_contains "LIMIT=50 reaches the query" "$(requests)" "max=50"
assert_not_contains "and the default is not also sent" "$(requests)" "max=25"

reset_stub "$RHYME_JSON"
run_datamuse syllables disappointment
assert_contains "syllables pins max=5" "$(requests)" "max=5"
assert_contains "syllables searches by letter pattern" "$(requests)" "sp=disappointment"

reset_stub "$RHYME_JSON"
run_datamuse_limit 50 syllables disappointment
assert_contains "syllables pins max=5 even under a LIMIT override" "$(requests)" "max=5"

reset_stub "$RHYME_JSON"
run_datamuse means cold winter morning
assert_eq "multi-word argument -> exit 0" "0" "$RC"
assert_contains "spaces are joined with '+' in the query" "$(requests)" "ml=cold+winter+morning"
assert_not_contains "no raw space survives into the URL" "$(requests)" "cold winter"

reset_stub '[]'
run_datamuse rhyme zzzzz
assert_eq "empty result set -> exit 0" "0" "$RC"
assert_eq "empty result set writes no rows" "0" "$(row_count)"
assert_eq "empty result set writes nothing to stdout" "" "$OUT"

reset_stub "$RHYME_JSON"
STUB_EXIT=6
run_datamuse rhyme lonely
assert_eq "a transport failure exits 4" "4" "$RC"
assert_eq "and no rows reach stdout" "0" "$(row_count)"
assert_eq "a transport failure prints exactly one stderr line" "1" "$(stderr_lines)"
assert_contains "the stderr line names the curl exit" "$ERR" "request failed (curl exit 6)"

reset_stub "$RHYME_JSON"
STUB_EXIT=22
run_datamuse rhyme lonely
assert_eq "an HTTP error (curl -f exit 22) exits 4" "4" "$RC"
assert_eq "an HTTP error prints exactly one stderr line" "1" "$(stderr_lines)"

reset_stub
STUB_EXIT=7
set_body near '[]'
set_body cons '[]'
run_datamuse family stranger
assert_eq "family exits 4 when its first request fails" "4" "$RC"
assert_eq "and family emits no rows" "0" "$(row_count)"

reset_stub 'not json at all'
run_datamuse rhyme lonely
assert_eq "malformed JSON exits 4" "4" "$RC"
assert_eq "malformed JSON emits no partial TSV" "0" "$(row_count)"
assert_eq "malformed JSON prints exactly one stderr line" "1" "$(stderr_lines)"
assert_contains "the stderr line names the unparsable reply" "$ERR" "unparsable reply"

reset_stub '{"word":"only","score":1097}'
run_datamuse rhyme lonely
assert_eq "a JSON object where an array is expected exits 4" "4" "$RC"
assert_eq "and emits no rows" "0" "$(row_count)"

reset_stub
set_body near '[
  {"word":"stranger","score":900,"numSyllables":2,"tags":["n"]},
  {"word":"danger","score":500,"numSyllables":2,"tags":["n"]}
]'
set_body cons '[
  {"word":"stranger","score":850,"numSyllables":2,"tags":["n","adj"]},
  {"word":"stringer","score":700,"numSyllables":2,"tags":["n"]}
]'
run_datamuse family stranger
assert_eq "family -> exit 0" "0" "$RC"
assert_eq "family issues exactly two requests" "2" "$(request_count)"
assert_contains "family requests near rhymes" "$(requests)" "rel_nry=stranger"
assert_contains "family requests consonance" "$(requests)" "rel_cns=stranger"
assert_eq "EACH family request sends md=s" "2" "$(requests_matching 'md=s')"
assert_eq "family dedupes by word, not by whole object" "3" "$(row_count)"
assert_eq "the surviving duplicate is the near-rhyme copy" "900" "$(row 1 | cut -f2)"
assert_eq "family rows keep the four-field shape" "0" "$(malformed_rows)"
assert_eq "family sorts by score across both sources (1)" "stranger" "$(row 1 | cut -f1)"
assert_eq "family sorts by score across both sources (2)" "stringer" "$(row 2 | cut -f1)"
assert_eq "family sorts by score across both sources (3)" "danger" "$(row 3 | cut -f1)"
assert_eq "the deduped row keeps its tags" "n" "$(row 1 | cut -f4)"

reset_stub
set_body near '[]'
set_body cons '[]'
run_datamuse family nothingrhymeswiththis
assert_eq "family with two empty result sets -> exit 0" "0" "$RC"
assert_eq "family with two empty result sets writes no rows" "0" "$(row_count)"

reset_stub
set_body near '[{"word":"danger","score":500,"numSyllables":2,"tags":["n"]}]'
set_body cons '[]'
run_datamuse_limit 40 family stranger
assert_eq "family under a LIMIT override -> exit 0" "0" "$RC"
assert_contains "family passes LIMIT to the near-rhyme request" "$(requests)" "rel_nry=stranger&md=s&max=40"
assert_contains "family passes LIMIT to the consonance request" "$(requests)" "rel_cns=stranger&md=s&max=40"
assert_eq "one side empty still yields the other side's rows" "1" "$(row_count)"

reset_stub "$RHYME_JSON"
run_datamuse rhyme lonely
assert_eq "no key before 2027-02-01 -> exit 0" "0" "$RC"
assert_eq "no key before 2027-02-01 still requests" "1" "$(request_count)"

reset_stub "$RHYME_JSON"
STUB_TODAY=20270131
run_datamuse rhyme lonely
assert_eq "no key on 2027-01-31 -> exit 0" "0" "$RC"

for day in 20270201 20280615; do
  reset_stub "$RHYME_JSON"
  STUB_TODAY=$day
  run_datamuse rhyme lonely
  assert_eq "no key on $day exits 3" "3" "$RC"
  assert_eq "no key on $day issues no request" "0" "$(request_count)"
  assert_eq "no key on $day writes nothing to stdout" "" "$OUT"
  assert_eq "no key on $day prints exactly one stderr line" "1" "$(stderr_lines)"
  assert_contains "the stderr line names the variable" "$ERR" "DATAMUSE_API_KEY is not set"
done

reset_stub "$RHYME_JSON"
STUB_TODAY=20270201
set_key ""
run_datamuse rhyme lonely
assert_eq "an empty key once required exits 3" "3" "$RC"

SECRET_KEY="dmk_Secret-Value.123"
reset_stub "$RHYME_JSON"
STUB_TODAY=20270201
set_key "$SECRET_KEY"
run_datamuse rhyme lonely
assert_eq "a well-formed key once required -> exit 0" "0" "$RC"
assert_eq "a well-formed key once required still requests" "1" "$(request_count)"
assert_not_contains "the key is never a curl argument" "$(requests)" "$SECRET_KEY"
assert_not_contains "the key never reaches stdout" "$OUT" "$SECRET_KEY"
assert_not_contains "the key never reaches stderr" "$ERR" "$SECRET_KEY"

reset_stub "$RHYME_JSON"
STUB_TODAY=20270201
set_key "$SECRET_KEY"
STUB_EXIT=6
run_datamuse rhyme lonely
assert_eq "a failed request with a key exits 4" "4" "$RC"
assert_not_contains "a failed request does not print the key" "$ERR" "$SECRET_KEY"

for bad in "has space" "semi;colon" "$(printf 'line\nbreak')"; do
  reset_stub "$RHYME_JSON"
  set_key "$bad"
  run_datamuse rhyme lonely
  assert_eq "a malformed key exits 3" "3" "$RC"
  assert_eq "a malformed key issues no request" "0" "$(request_count)"
  assert_eq "a malformed key prints exactly one stderr line" "1" "$(stderr_lines)"
  assert_contains "the stderr line says malformed" "$ERR" "DATAMUSE_API_KEY is malformed"
  assert_not_contains "the malformed key is not echoed" "$ERR" "${bad%% *}"
done

reset_stub "$RHYME_JSON"
set_key "$(printf 'x%.0s' {1..257})"
run_datamuse rhyme lonely
assert_eq "a key over 256 characters exits 3" "3" "$RC"

reset_stub "$RHYME_JSON"
set_key "$(printf 'x%.0s' {1..256})"
run_datamuse rhyme lonely
assert_eq "a 256-character key is accepted" "0" "$RC"

reset_stub
run_datamuse rhyme 'a&b#c{1,2}'
assert_contains "query delimiters in the word are percent-encoded" "$(requests)" "rel_rhy=a%26b%23c%7B1%2C2%7D&md=s"
assert_contains "curl runs with URL globbing off" "$(requests)" "-fsSg"

NO_TOOL_BIN="$TEST_TMPDIR/no-tool-bin"
mkdir -p "$NO_TOOL_BIN"
ln -s "$STUB_BIN/curl" "$NO_TOOL_BIN/curl"
RC=0
PATH="$NO_TOOL_BIN" DATAMUSE_STUB_DATA="$STUB_DATA" "$BASH" "$SCRIPT" rhyme lonely >"$STDOUT_FILE" 2>"$STDERR_FILE" || RC=$?
assert_eq "jq missing exits 4" "4" "$RC"
assert_contains "jq missing names jq" "$(cat "$STDERR_FILE")" "jq is not installed"
rm "$NO_TOOL_BIN/curl"
ln -s "$(command -v jq)" "$NO_TOOL_BIN/jq"
RC=0
PATH="$NO_TOOL_BIN" "$BASH" "$SCRIPT" rhyme lonely >"$STDOUT_FILE" 2>"$STDERR_FILE" || RC=$?
assert_eq "curl missing exits 4" "4" "$RC"
assert_contains "curl missing names curl" "$(cat "$STDERR_FILE")" "curl is not installed"

reset_stub
cp "$SCRIPT_DIR/fixtures/datamuse-near-orange.json" "$STUB_DATA/near.json"
set_body cons '[]'
run_datamuse family orange
assert_eq "the captured near-rhyme reply parses on its own" "0" "$RC"
assert_eq "and yields one row per captured entry" "25" "$(row_count)"

reset_stub
cp "$SCRIPT_DIR/fixtures/datamuse-near-orange.json" "$STUB_DATA/near.json"
set_body cons 'not json'
run_datamuse family orange
assert_eq "family with an unparsable second reply exits 4" "4" "$RC"
assert_eq "and family emits no rows" "0" "$(row_count)"
assert_eq "and prints exactly one stderr line" "1" "$(stderr_lines)"

reset_stub
STUB_TODAY=20270201
run_datamuse --help
assert_eq "--help needs no key once required" "0" "$RC"
assert_contains "--help documents exit code 3" "$ERR" "3  API key missing"
assert_contains "--help documents exit code 4" "$ERR" "4  request failed"
assert_contains "--help documents DATAMUSE_API_KEY" "$ERR" "DATAMUSE_API_KEY=<key>"

reset_stub
STUB_TODAY=20270201
run_datamuse rhyme
assert_eq "a usage error stays exit 1 when the key is missing" "1" "$RC"

[[ $FAILED -eq 0 ]] || exit 1
echo "All cases passed ($CASE_NUM)."
