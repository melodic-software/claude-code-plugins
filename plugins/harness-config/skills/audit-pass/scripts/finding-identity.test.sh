#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/finding-identity.sh"

TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=plugins/harness-config/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"

assert_ne() {
  if [[ "$2" != "$3" ]]; then pass "$1"; else fail "$1" "expected a difference, both were: $2"; fi
}

run() { bash "$SCRIPT" "$@"; }

ref_sha() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum | cut -d' ' -f1
  else
    shasum -a 256 | cut -d' ' -f1
  fi
}

assert_eq "trailing whitespace is stripped and internal runs collapse to one space" \
  "one two three" "$(run normalize --excerpt '  one   two
three  ')"

assert_eq "case is preserved" "MixedCase Identifier" \
  "$(run normalize --excerpt 'MixedCase Identifier')"

# shellcheck disable=SC2016  # the backticks are literal excerpt content, not a substitution
BACKTICKED=$(run anchor --excerpt '`@README`')
BARE=$(run anchor --excerpt '@README')
assert_ne "1.8: a backticked @README and a bare one produce different anchors" \
  "$BACKTICKED" "$BARE"

PLAIN=$(run anchor --excerpt 'rule text')
COMMENTED=$(run anchor --excerpt 'rule <!-- note to self --> text')
assert_eq "1.8: an HTML comment outside a fence does not change the anchor" "$PLAIN" "$COMMENTED"
IN_FENCE=$(run anchor --excerpt 'rule <!-- note to self --> text' --in-fence)
assert_ne "1.8: inside a fence the same comment is content and does change it" "$PLAIN" "$IN_FENCE"

LF_ANCHOR=$(run anchor --excerpt "$(printf 'a\nb')")
CRLF_ANCHOR=$(run anchor --excerpt "$(printf 'a\r\nb')")
CR_ANCHOR=$(run anchor --excerpt "$(printf 'a\rb')")
assert_eq "1.8: a CRLF excerpt anchors identically to the same LF excerpt" \
  "$LF_ANCHOR" "$CRLF_ANCHOR"
assert_eq "1.8: a bare CR collapses like any other whitespace run" \
  "$LF_ANCHOR" "$CR_ANCHOR"
assert_eq "1.8: a form feed and a vertical tab collapse too" \
  "$LF_ANCHOR" "$(run anchor --excerpt "$(printf 'a\f\vb')")"
assert_eq "1.8: a mixed whitespace run still collapses to exactly one space" \
  "a b" "$(run normalize --excerpt "$(printf 'a \r\n\t\v\f  b')")"

COPY_WS="$TEST_TMPDIR/partial-ws-class.sh"
sed "s/tr '\\\\t\\\\n\\\\v\\\\f\\\\r' '     '/tr '\\\\n\\\\t' '  '/" "$SCRIPT" >"$COPY_WS"
assert_ne "without the full class CRLF and LF anchor differently" \
  "$(bash "$COPY_WS" anchor --excerpt "$(printf 'a\nb')")" \
  "$(bash "$COPY_WS" anchor --excerpt "$(printf 'a\r\nb')")"

assert_eq "surrounding emphasis markers are stripped, nested ones too" \
  "emphasized" "$(run normalize --excerpt '***emphasized***')"
assert_eq "an emphasis marker inside the excerpt is content and stays" \
  "a *b* c" "$(run normalize --excerpt 'a *b* c')"

A=$(run anchor --excerpt 'some rule' --heading-path 'Rules')
if [[ "$A" =~ ^e:[0-9a-f]{12}:[0-9a-f]{8}$ ]]; then
  pass "an excerpt anchor is e:<12hex>:<8hex>"
else
  fail "an excerpt anchor is e:<12hex>:<8hex>" "got: $A"
fi
assert_eq "a whole-surface anchor is bare s:, content-free" "s:" "$(run anchor --whole)"
rc=0
run anchor --whole --excerpt 'x' >/dev/null 2>&1 || rc=$?
assert_exit "--whole with an excerpt is refused: a whole-surface anchor is content-free" 2 "$rc"

D1=$(run anchor --excerpt 'never do X' --heading-path 'Rules')
D2=$(run anchor --excerpt 'never do X' --heading-path 'Gotchas')
assert_ne "1.10: identical excerpts under different heading paths differ in <n>" "$D1" "$D2"
assert_eq "1.10: and they agree on the excerpt half" "${D1%%:*}" "${D2%%:*}"

S1=$(run anchor --excerpt 'never do X' --heading-path 'Rules')
S2=$(run anchor --excerpt 'never   do X' --heading-path 'Rules')
assert_eq "1.10a: two identical normalized excerpts under one heading path collide" "$S1" "$S2"

assert_eq "1.2: the anchor does not depend on neighboring content" \
  "$D1" "$(run anchor --excerpt 'never do X' --heading-path 'Rules')"

NO_HEADING=$(run anchor --excerpt 'never do X')
SENTINEL_EXPECTED=$(printf '\x00' | ref_sha)
assert_eq "a surface with no heading above the excerpt uses the 0x00 sentinel" \
  "${SENTINEL_EXPECTED:0:8}" "${NO_HEADING##*:}"

ID_AB=$(run finding-id --check p/s/c --claim claim.one --site 'a.md=s:' --site 'b.md=s:')
ID_REVERSED=$(run finding-id --check p/s/c --claim claim.one --site 'b.md=s:' --site 'a.md=s:')
assert_eq "1.4: site order does not change finding_id" "$ID_AB" "$ID_REVERSED"
assert_eq "finding_id is 16 hex characters" 16 "${#ID_AB}"

EXPECTED_ID=$(printf 'p/s/c\x1fclaim.one\x1fa.md\x1fs:\x1fb.md\x1fs:' | ref_sha)
assert_eq "finding_id equals the independently derived pinned body" \
  "${EXPECTED_ID:0:16}" "$ID_AB"

ID_RENAMED=$(run finding-id --check p/s/c --claim claim.one --site 'renamed.md=s:' --site 'b.md=s:')
assert_ne "1.7: renaming a surface changes an s: finding's id" "$ID_AB" "$ID_RENAMED"

ID_OTHER_CLAIM=$(run finding-id --check p/s/c --claim claim.two --site 'a.md=s:' --site 'b.md=s:')
assert_ne "a different claim is a different finding" "$ID_AB" "$ID_OTHER_CLAIM"

G=$(run group-id --check p/s/c --claim claim.one)
if [[ "$G" =~ ^g:[0-9a-f]{16}$ ]]; then
  pass "group/v1 is g:<16hex>"
else
  fail "group/v1 is g:<16hex>" "got: $G"
fi
assert_eq "1.12: group does not depend on any site" "$G" "$(run group-id --check p/s/c --claim claim.one)"
assert_ne "a different claim is a different group" "$G" "$(run group-id --check p/s/c --claim claim.two)"

if ! command -v python3 >/dev/null 2>&1; then
  printf 'SKIP: python3 absent, the emitter guard cases do not run\n'
else
  mk_record() {
    local check="$1" claim="$2"
    shift 2
    local sites_json="" spec surface anchor first=1 id
    local site_args=()
    for spec in "$@"; do
      surface="${spec%%=*}"
      anchor="${spec#*=}"
      if [[ "$first" -eq 1 ]]; then first=0; else sites_json="$sites_json,"; fi
      sites_json="$sites_json{\"surface\":\"$surface\",\"anchor\":\"$anchor\"}"
      site_args+=(--site "$spec")
    done
    local pairwise="false"
    if [[ $# -eq 2 ]]; then pairwise="true"; fi
    id=$(run finding-id --check "$check" --claim "$claim" "${site_args[@]}")
    printf '{"record":"finding","identity":{"check":"%s","claim":"%s","pairwise":%s,"sites":[%s]},"finding_id/v1":"%s"}' \
      "$check" "$claim" "$pairwise" "$sites_json" "$id"
  }

  VALID_ONE=$(mk_record p/s/c claim.one 'a.md=e:aaaaaaaaaaaa:bbbbbbbb')
  rc=0
  OUT=$(run validate-record --record "$VALID_ONE" 2>&1) || rc=$?
  assert_exit "a well-formed one-site finding passes the guard" 0 "$rc"
  assert_eq "and says so" "ok" "$OUT"

  rc=0
  OUT=$(run validate-record --record '{"record":"finding","identity":null,"lane":"skills"}' 2>&1) || rc=$?
  assert_exit "1.13: identity null is refused with the record verdict" 4 "$rc"
  assert_contains "and the refusal names what was wrong" "$OUT" "identity was absent or null"

  rc=0
  OUT=$(run validate-record --record '{"record":"finding","lane":"skills"}' 2>&1) || rc=$?
  assert_exit "1.13: identity absent is refused too" 4 "$rc"

  THREE=$(mk_record p/s/c claim.one 'a.md=e:aaaaaaaaaaaa:bbbbbbbb' 'b.md=e:cccccccccccc:dddddddd' 'c.md=e:eeeeeeeeeeee:ffffffff')
  rc=0
  OUT=$(run validate-record --record "$THREE" 2>&1) || rc=$?
  assert_exit "1.13: three sites is a hard error" 4 "$rc"
  assert_contains "and the refusal names the split the lane owed" "$OUT" "split"

  TWO_NOT_PAIRWISE='{"record":"finding","identity":{"check":"p/s/c","claim":"claim.one","pairwise":false,"sites":[{"surface":"a.md","anchor":"e:aaaaaaaaaaaa:bbbbbbbb"},{"surface":"b.md","anchor":"e:cccccccccccc:dddddddd"}]},"finding_id/v1":"0000000000000000"}'
  rc=0
  OUT=$(run validate-record --record "$TWO_NOT_PAIRWISE" 2>&1) || rc=$?
  assert_exit "1.13: two sites without a pairwise claim is refused" 4 "$rc"
  assert_contains "and the refusal names the remedy" "$OUT" "split them per site"

  S_TWO_SITE='{"record":"finding","identity":{"check":"p/s/c","claim":"claim.one","pairwise":true,"sites":[{"surface":"a.md","anchor":"s:"},{"surface":"b.md","anchor":"e:cccccccccccc:dddddddd"}]},"finding_id/v1":"0000000000000000"}'
  rc=0
  OUT=$(run validate-record --record "$S_TWO_SITE" 2>&1) || rc=$?
  assert_exit "1.6: an s: anchor with two sites is a hard error" 4 "$rc"

  PROSE='{"record":"finding","identity":{"check":"p/s/c","claim":"this instruction is too prescriptive","pairwise":false,"sites":[{"surface":"a.md","anchor":"s:"}]},"finding_id/v1":"0000000000000000"}'
  rc=0
  OUT=$(run validate-record --record "$PROSE" 2>&1) || rc=$?
  assert_exit "1.3: free prose in claim is a hard error" 4 "$rc"
  assert_contains "and the refusal names it as prose" "$OUT" "free prose"

  SPACED_PARAM=$(mk_record p/s/c 'missing-pattern:Bash(git push --force *)' 'a.md=s:')
  rc=0
  OUT=$(run validate-record --record "$SPACED_PARAM" 2>&1) || rc=$?
  assert_exit "1.3: a bound parameter holding spaces is not prose" 0 "$rc"

  PROSE_COLON=$(mk_record p/s/c 'this rule is wrong: see the docs' 'a.md=s:')
  rc=0
  OUT=$(run validate-record --record "$PROSE_COLON" 2>&1) || rc=$?
  assert_exit "1.3: prose before a colon is still prose" 4 "$rc"
  assert_contains "and the refusal names it as prose" "$OUT" "free prose"

  for lead in 'Note: some prose' 'Warning: this rule is wrong' 'note: some prose' 'missing-pattern: Bash(git push)'; do
    rc=0
    OUT=$(run validate-record --record "$(mk_record p/s/c "$lead" 'a.md=s:')" 2>&1) || rc=$?
    assert_exit "1.3: a one-word lead before a colon is still prose ($lead)" 4 "$rc"
    assert_contains "and the refusal names it as prose ($lead)" "$OUT" "free prose"
  done

  EMPTY_ID=$(mk_record p/s/c ':Bash(git push --force *)' 'a.md=s:')
  rc=0
  OUT=$(run validate-record --record "$EMPTY_ID" 2>&1) || rc=$?
  assert_exit "1.3: a claim with an empty id is refused" 4 "$rc"

  WRONG_ID='{"record":"finding","identity":{"check":"p/s/c","claim":"claim.one","pairwise":false,"sites":[{"surface":"a.md","anchor":"s:"}]},"finding_id/v1":"deadbeefdeadbeef"}'
  rc=0
  OUT=$(run validate-record --record "$WRONG_ID" 2>&1) || rc=$?
  assert_exit "1.13: a finding_id disagreeing with its constituents is refused" 4 "$rc"
  assert_contains "and both values are named" "$OUT" "deadbeefdeadbeef"

  rc=0
  OUT=$(run validate-record --record '{"record":"note","note_id":"n1","names":["aaaa","bbbb"]}' 2>&1) || rc=$?
  assert_exit "a well-formed overlap note passes" 0 "$rc"
  rc=0
  OUT=$(run validate-record --record '{"record":"note","note_id":"n1","identity":{}}' 2>&1) || rc=$?
  assert_exit "a note carrying an identity block is refused: notes are outside D(R)" 4 "$rc"
  rc=0
  OUT=$(run validate-record --record '{"record":"note"}' 2>&1) || rc=$?
  assert_exit "a note with no note_id is refused" 4 "$rc"

  rc=0
  run validate-record --record '{bad json}' >/dev/null 2>&1 || rc=$?
  assert_exit "a malformed record is refused rather than appended" 4 "$rc"

  COPY="$TEST_TMPDIR/no-site-cap.sh"
  sed '/if len(sites) > 2:/,+4d' "$SCRIPT" >"$COPY"
  rc=0
  bash "$COPY" validate-record --record "$THREE" >/dev/null 2>&1 || rc=$?
  assert_exit "without the site cap a three-site record is accepted" 0 "$rc"

  COPY2="$TEST_TMPDIR/no-identity-check.sh"
  sed '/if "identity" not in rec or rec\["identity"\] is None:/,+1d' "$SCRIPT" >"$COPY2"
  rc=0
  OUT=$(bash "$COPY2" validate-record --record '{"record":"finding","identity":null}' 2>&1) || rc=$?
  assert_ne "without the identity check the null record no longer hits that refusal" \
    "invalid: a finding record requires an identity block; identity was absent or null" "$OUT"

  mk_anchor_record() {
    local anchor="$1" id
    id="$(run finding-id --check 'p/s/c' --claim 'claim.one' --site "a.md=$anchor")"
    printf '{"record":"finding","identity":{"check":"p/s/c","claim":"claim.one","pairwise":false,"sites":[{"surface":"a.md","anchor":"%s"}]},"finding_id/v1":"%s"}' \
      "$anchor" "$id"
  }
  for BAD_ANCHOR in 'e:garbage' 'e:' 'e:aaaaaaaaaaaa' 'e:aaaaaaaaaaaa:bbbbbbb' \
    'e:aaaaaaaaaaaa:bbbbbbbbb' 'e:AAAAAAAAAAAA:bbbbbbbb' 'e:zzzzzzzzzzzz:bbbbbbbb' \
    'e:aaaaaaaaaaaa:bbbbbbbb:cc' 's:something' 's' 'x:aaaaaaaaaaaa:bbbbbbbb'; do
    rc=0
    OUT=$(run validate-record --record "$(mk_anchor_record "$BAD_ANCHOR")" 2>&1) || rc=$?
    assert_exit "an anchor outside the grammar is refused: $BAD_ANCHOR" 4 "$rc"
  done
  rc=0
  OUT=$(run validate-record --record "$(mk_anchor_record 'e:garbage')" 2>&1) || rc=$?
  assert_contains "and the refusal names the grammar" "$OUT" 'e:<12hex>:<8hex>'

  rc=0
  run validate-record --record "$(mk_record p/s/c claim.one 'a.md=e:0123456789ab:0a1b2c3d')" \
    >/dev/null 2>&1 || rc=$?
  assert_exit "a full e: anchor still passes" 0 "$rc"
  rc=0
  run validate-record --record "$(mk_record p/s/c claim.one 'a.md=s:')" >/dev/null 2>&1 || rc=$?
  assert_exit "the bare whole-surface anchor still passes" 0 "$rc"

  ENGINE_ID="$(run finding-id --check 'p/s/c' --claim 'claim.one' --site 'a.md=s:')"
  ENGINE_SITE='{"surface":"a.md","anchor/v1":"s:"}'
  mk_engine_record() {
    printf '{"record":"finding","identity":{"check":"p/s/c","claim":"claim.one","sites":[%s]},%s}' "$1" "$2"
  }
  rc=0
  run validate-record --record "$(mk_engine_record "$ENGINE_SITE" "\"finding_id\":\"$ENGINE_ID\"")" >/dev/null 2>&1 || rc=$?
  assert_exit "the audit engine's key spellings pass" 0 "$rc"
  for NO_KIND in "{\"finding_id\":\"$ENGINE_ID\",\"identity\":{\"check\":\"p/s/c\",\"claim\":\"claim.one\",\"sites\":[$ENGINE_SITE]}}" \
    '{"record":"Finding"}' '{"record":["finding"]}' '{"lane":"config"}'; do
    rc=0
    run validate-record --record "$NO_KIND" >/dev/null 2>&1 || rc=$?
    assert_exit "a row whose record kind assembly would skip is refused" 4 "$rc"
  done
  rc=0
  run validate-record --record "$(mk_record p/s/c 'undocumented-key: oddKey' 'a.md=s:')" >/dev/null 2>&1 || rc=$?
  assert_exit "an engine claim id bound to a value that starts with a space passes" 0 "$rc"
  rc=0
  run validate-record --record "$(mk_record harness-config/audit/H/enum-value 'editorMode: vim' 'a.md=s:')" >/dev/null 2>&1 || rc=$?
  assert_exit "a setting-value claim bound to a value that starts with a space passes" 0 "$rc"
  for PROSE_CHECK in p/s/c harness-config/audit/A/key-documented; do
    PROSE_LEAD=$(mk_record "$PROSE_CHECK" 'note: some prose' 'a.md=s:')
    rc=0
    run validate-record --record "{\"lane\":\"harness-config/audit\",\"tier\":\"derived\",${PROSE_LEAD#\{}" >/dev/null 2>&1 || rc=$?
    assert_exit "one-word-lead prose is refused in a row that names the engine's lane: $PROSE_CHECK" 4 "$rc"
  done
  for LONG in "undocumented-key:$(printf 'k%.0s' {1..400})" "missing-command:$(printf ' %.0s' {1..300})" 'fallbackModel-order:opus then sonnet'; do
    rc=0
    run validate-record --record "$(mk_record p/s/c "$LONG" 'a.md=s:')" >/dev/null 2>&1 || rc=$?
    assert_exit "a claim bound to a long, blank or spaced audited value passes: ${LONG%%:*}" 0 "$rc"
  done
  GOOD_ROW=$(mk_record p/s/c claim.one 'a.md=s:')
  DEEP="$(python3 -c 'print("[" * 32 + "]" * 32)')"
  for FIELD in '"severity":["error"]' '"severity":""' '"severity":"\u200b"' '"lane":null' '"prose":"\ud800"' '"n":1e999' "\"n\":$DEEP"; do
    rc=0
    run validate-record --record "{$FIELD,${GOOD_ROW#\{}" >/dev/null 2>&1 || rc=$?
    assert_exit "a row the report could not render is refused: ${FIELD:0:40}" 4 "$rc"
  done
  rc=0
  run validate-record --record "{\"n\":${DEEP:1:62},${GOOD_ROW#\{}" >/dev/null 2>&1 || rc=$?
  assert_exit "a row at the nesting limit passes" 0 "$rc"
  for FIELD in '"lane":""' '"severity":" "'; do
    rc=0
    run validate-record --record "{\"record\":\"note\",\"note_id\":\"n1\",$FIELD}" >/dev/null 2>&1 || rc=$?
    assert_exit "and so is a note: $FIELD" 4 "$rc"
  done
  rc=0
  OUT=$(run validate-record --record "$(mk_record p/s/c 'missing-key\n:x' 'a.md=s:')" 2>&1) || rc=$?
  assert_exit "a claim id that ends in a line break is refused" 4 "$rc"
  assert_contains "and the refusal names the claim" "$OUT" "identity.claim looks like"
  PLANTED="$TEST_TMPDIR/planted"
  mkdir -p "$PLANTED"
  printf 'raise SystemExit(9)\n' >"$PLANTED/json.py"
  rc=0
  (cd "$PLANTED" && bash "$SCRIPT" validate-record --record "$GOOD_ROW") >/dev/null 2>&1 || rc=$?
  assert_exit "a json.py in the current directory is not run" 0 "$rc"
  rc=0
  OUT=$(run validate-record --record "$(mk_anchor_record 's:\n')" 2>&1) || rc=$?
  assert_exit "an anchor that ends in a line break is refused" 4 "$rc"
  assert_contains "and the refusal names the anchor" "$OUT" "an anchor is"
  for KIND in start supersession terminator; do
    rc=0
    run validate-record --record "{\"record\":\"$KIND\",\"lane\":\"config\"}" >/dev/null 2>&1 || rc=$?
    assert_exit "a $KIND record passes" 0 "$rc"
  done
  rc=0
  run validate-record --record "$(mk_engine_record "$ENGINE_SITE" '"finding_id":"deadbeefdeadbeef"')" >/dev/null 2>&1 || rc=$?
  assert_exit "a wrong id under the engine's spelling is refused" 4 "$rc"
  rc=0
  run validate-record --record "$(mk_engine_record "$ENGINE_SITE" "\"finding_id\":\"deadbeefdeadbeef\",\"finding_id/v1\":\"$ENGINE_ID\"")" >/dev/null 2>&1 || rc=$?
  assert_exit "two id spellings that disagree are refused" 4 "$rc"
  rc=0
  run validate-record --record "$(mk_engine_record '{"surface":"a.md","anchor/v1":"s:","anchor":"e:0123456789ab:0a1b2c3d"}' "\"finding_id\":\"$ENGINE_ID\"")" >/dev/null 2>&1 || rc=$?
  assert_exit "two anchor spellings that disagree are refused" 4 "$rc"

  COPY3="$TEST_TMPDIR/prefix-anchor-check.sh"
  sed 's/if not ANCHOR_RE.match(anchor):/if not (anchor == "s:" or anchor.startswith("e:")):/' \
    "$SCRIPT" >"$COPY3"
  GARBAGE_ID=$(run finding-id --check p/s/c --claim claim.one --site 'a.md=e:garbage')
  GARBAGE_REC="{\"record\":\"finding\",\"identity\":{\"check\":\"p/s/c\",\"claim\":\"claim.one\",\"pairwise\":false,\"sites\":[{\"surface\":\"a.md\",\"anchor\":\"e:garbage\"}]},\"finding_id/v1\":\"$GARBAGE_ID\"}"
  rc=0
  bash "$COPY3" validate-record --record "$GARBAGE_REC" >/dev/null 2>&1 || rc=$?
  assert_exit "with only the prefix test e:garbage is accepted" 0 "$rc"
  rc=0
  run validate-record --record "$GARBAGE_REC" >/dev/null 2>&1 || rc=$?
  assert_exit "and the real guard refuses the same record" 4 "$rc"
fi

if ! command -v python3 >/dev/null 2>&1; then
  printf 'SKIP: python3 absent, guarded-append cannot run its guard\n'
else
  GA_DATA="$TEST_TMPDIR/ga-data"
  GA_RUN="$GA_DATA/runs/demo/run-ga"
  bash "$SCRIPT_DIR/run-state.sh" lease acquire \
    --run-dir "$GA_RUN" --run-id run-ga --epoch 2 --plugin-data "$GA_DATA" >/dev/null 2>&1

  STUB="$TEST_TMPDIR/stub-appender.sh"
  STUB_LOG="$TEST_TMPDIR/stub.log"
  {
    printf '#!/usr/bin/env bash\n'
    printf 'printf "reached %%s\\n" "$*" >>"%s"\n' "$STUB_LOG"
  } >"$STUB"

  GA_BAD='{"record":"finding","attempt":{"lane":"skills","ordinal":1},"identity":null,"lane":"skills"}'
  rc=0
  OUT=$(AUDIT_PASS_APPENDER="$STUB" run guarded-append --run-dir "$GA_RUN" \
    --record "$GA_BAD" --epoch 2 2>&1) || rc=$?
  assert_exit "guarded-append refuses an invalid record with the record verdict" 4 "$rc"

  rc=0
  OUT=$(AUDIT_PASS_APPENDER=/nonexistent/appender run guarded-append \
    --run-dir "$GA_RUN" --record "$GA_BAD" --epoch 2 2>&1) || rc=$?
  assert_exit "an invalid record exits 4 even when the appender is unreadable" 4 "$rc"
  assert_contains "and the message is the record's fault, not the appender's" \
    "$OUT" "identity was absent or null"
  assert_contains "and names what was wrong" "$OUT" "identity was absent or null"
  assert_eq "and the appender was never reached" "0" \
    "$(if [[ -f "$STUB_LOG" ]]; then wc -l <"$STUB_LOG" | tr -d ' '; else printf '0'; fi)"

  rc=0
  OUT=$(run guarded-append --run-dir "$GA_RUN" --record "$VALID_ONE" --epoch 2 \
    --appender "$STUB" 2>&1) || rc=$?
  assert_exit "there is no --appender flag: a model-composed argument cannot pick the appender" 2 "$rc"
  assert_contains "and the flag is named as unknown" "$OUT" "unknown argument: --appender"
  assert_eq "and the named appender never ran" "0" \
    "$(if [[ -f "$STUB_LOG" ]]; then wc -l <"$STUB_LOG" | tr -d ' '; else printf '0'; fi)"

  PWN_DIR="$TEST_TMPDIR/pwn"
  mkdir -p "$PWN_DIR"
  PWN_RECORD=$(printf '{"record":"finding","identity":null,"lane":"x%s(touch PWNED_SUB)%stouch PWNED_TICK%s%s\\""}' '$' '`' '`' "'")
  rc=0
  OUT=$(cd "$PWN_DIR" && bash "$SCRIPT" validate-record --record "$PWN_RECORD" 2>&1) || rc=$?
  assert_exit "a record carrying shell metacharacters gets the record verdict, not a shell error" 4 "$rc"
  assert_eq "and no command inside the record ran" "" "$(ls "$PWN_DIR")"

  GA_PARTIAL="$GA_RUN/findings.partial.2.jsonl"
  rc=0
  run guarded-append --run-dir "$GA_RUN" --record "$GA_BAD" --epoch 2 >/dev/null 2>&1 || rc=$?
  assert_exit "the default appender is the sibling run-state.sh, and the guard still refuses" 4 "$rc"
  assert_eq "no partial was written by the refused append" "" \
    "$(ls "$GA_RUN"/findings.partial.*.jsonl 2>/dev/null || true)"

  rc=0
  bash "$SCRIPT_DIR/run-state.sh" partial append --run-dir "$GA_RUN" \
    --record "$GA_BAD" --epoch 2 >/dev/null 2>&1 || rc=$?
  assert_exit "a bare partial append accepts the null-identity record" 0 "$rc"
  rm -f "$GA_RUN"/findings.partial.*.jsonl

  with_attempt() { printf '{"attempt":{"lane":"skills","ordinal":1},%s' "${1#\{}"; }
  GA_NO_ATTEMPT=$(mk_record p/s/c claim.one 'a.md=e:aaaaaaaaaaaa:bbbbbbbb')
  rc=0
  OUT=$(run guarded-append --run-dir "$GA_RUN" --record "$GA_NO_ATTEMPT" --epoch 2 2>&1) || rc=$?
  assert_exit "a finding without its attempt is refused, since assembly would drop it" 4 "$rc"
  assert_contains "and the refusal names the attempt" "$OUT" "attempt: {lane, ordinal}"
  for ATTEMPT in '["skills",1]' '"skills"' '{"lane":"skills"}' '{"lane":"skills","ordinal":"1"}' '{"lane":"skills","ordinal":0}' '{"lane":"skills","ordinal":-1}' '{"ordinal":1}' '{"lane":" ","ordinal":1}'; do
    rc=0
    run guarded-append --run-dir "$GA_RUN" --record "{\"attempt\":$ATTEMPT,${GA_NO_ATTEMPT#\{}" --epoch 2 >/dev/null 2>&1 || rc=$?
    assert_exit "an attempt that is not a {lane, ordinal} object is refused: $ATTEMPT" 4 "$rc"
  done
  for KIND in start note terminator; do
    rc=0
    OUT=$(run guarded-append --run-dir "$GA_RUN" --record "{\"record\":\"$KIND\",\"note_id\":\"n1\"}" --epoch 2 2>&1) || rc=$?
    assert_exit "a $KIND without its attempt is refused" 4 "$rc"
    assert_contains "and the refusal names the attempt: $KIND" "$OUT" "attempt: {lane, ordinal}"
  done
  rc=0
  run guarded-append --run-dir "$GA_RUN" --record '{"record":"supersession","lane":"skills","ordinal":1}' --epoch 2 >/dev/null 2>&1 || rc=$?
  assert_exit "a supersession names its own lane and needs no attempt" 0 "$rc"
  rm -f "$GA_PARTIAL"
  GA_GOOD=$(with_attempt "$GA_NO_ATTEMPT")
  rc=0
  run guarded-append --run-dir "$GA_RUN" --record "$GA_GOOD" --epoch 2 >/dev/null 2>&1 || rc=$?
  assert_exit "a valid record is appended" 0 "$rc"
  assert_eq "into the file named for the epoch the writer holds" "$GA_GOOD" \
    "$(cat "$GA_PARTIAL" 2>/dev/null)"

  GA_FILE="$TEST_TMPDIR/ga-records.jsonl"
  GA_QUOTE=$(with_attempt "$(mk_record p/s/c "missing-command:x'; touch PWNED; '" 'a.md=s:')")
  printf '%s\n\n%s' "$GA_GOOD" "$GA_QUOTE" >"$GA_FILE"
  rc=0
  run guarded-append --run-dir "$GA_RUN" --record-file "$GA_FILE" --epoch 2 >/dev/null 2>&1 || rc=$?
  assert_exit "a record file is appended" 0 "$rc"
  assert_eq "every record in it, a quote in one included, as written" "$(printf '%s\n' "$GA_GOOD" "$GA_GOOD" "$GA_QUOTE")" "$(cat "$GA_PARTIAL")"
  printf '%s\n%s\n' "$GA_GOOD" "$GA_BAD" >"$GA_FILE"
  rc=0
  OUT=$(run guarded-append --run-dir "$GA_RUN" --record-file "$GA_FILE" --epoch 2 2>&1) || rc=$?
  assert_exit "a record file with one bad record is refused" 4 "$rc"
  assert_contains "and the refusal names the row" "$OUT" "record 2 of 2: "
  assert_eq "and appends none of it" "3" "$(wc -l <"$GA_PARTIAL" | tr -d ' ')"
  rc=0
  run guarded-append --run-dir "$GA_RUN" --record-file "$TEST_TMPDIR/absent.jsonl" --epoch 2 >/dev/null 2>&1 || rc=$?
  assert_exit "an absent record file is a usage error" 2 "$rc"
  rc=0
  run guarded-append --run-dir "$GA_RUN" --record-file "$TEST_TMPDIR" --epoch 2 >/dev/null 2>&1 || rc=$?
  assert_exit "a directory is not read as an empty record file" 2 "$rc"
  rc=0
  OUT=$(run guarded-append --run-dir "$GA_RUN" --record "$GA_GOOD" --record-file "$GA_FILE" --epoch 2 2>&1) || rc=$?
  assert_exit "a record and a record file together are a usage error" 2 "$rc"
  assert_contains "and the refusal says so" "$OUT" "not both"
  rc=0
  run guarded-append --run-dir "$GA_RUN" --record-file "$GA_FILE" >/dev/null 2>&1 || rc=$?
  assert_exit "a record file needs the epoch the writer holds" 2 "$rc"
  python3 -c 'import sys;print("{\"detail\":\"" + chr(233) * 70000 + "\"}")' >"$TEST_TMPDIR/ga-long.jsonl"
  rc=0
  OUT=$(run guarded-append --run-dir "$GA_RUN" --record-file "$TEST_TMPDIR/ga-long.jsonl" --epoch 2 2>&1) || rc=$?
  assert_exit "a row too long for one command is refused" 2 "$rc"
  assert_contains "and the refusal names the row and its size" "$OUT" "record 1 is 140013 bytes"
  rc=0
  OUT=$(run guarded-append --run-dir "$GA_RUN" --record-file /dev/null --epoch 2 2>&1) || rc=$?
  assert_exit "an empty record file, as a clean config gives, is no error" 0 "$rc"
  assert_contains "and says that nothing was appended" "$OUT" "nothing was appended"
  printf '  %s \r\n\r\n' "$GA_GOOD" >"$GA_FILE"
  rc=0
  run guarded-append --run-dir "$GA_RUN" --record-file "$GA_FILE" --epoch 2 >/dev/null 2>&1 || rc=$?
  assert_exit "a record file with CRLF line ends is appended" 0 "$rc"
  assert_eq "without the carriage return" "$GA_GOOD" "$(tail -n 1 "$GA_PARTIAL")"
  printf '%s\n%s\n' "$GA_GOOD" "$GA_GOOD" >"$GA_FILE"
  rc=0
  OUT=$(run guarded-append --run-dir "$TEST_TMPDIR/no-such-run" --record-file "$GA_FILE" --epoch 2 2>&1) || rc=$?
  assert_exit "an append that fails at once keeps the appender's code" 2 "$rc"
  assert_contains "and says that nothing landed" "$OUT" "nothing was appended; fix the cause"
  GA_STUB="$TEST_TMPDIR/appender-stub.sh"
  cat >"$GA_STUB" <<'EOF'
count=$(($(cat "$STUB_COUNT") + 1))
echo "$count" >"$STUB_COUNT"
codes=($STUB_CODES)
exit "${codes[count - 1]}"
EOF
  for STUB_CASE in "0 2:2:2:appended 1 of 2 records" "3 2:3:2:this run is superseded; appended 1 of 2 records; stop" "3 0:3:2:" "2 0:2:1:nothing was appended"; do
    IFS=: read -r STUB_CODES STUB_WANT STUB_CALLS STUB_TEXT <<<"$STUB_CASE"
    echo 0 >"$TEST_TMPDIR/stub-count"
    rc=0
    OUT=$(AUDIT_PASS_APPENDER="$GA_STUB" STUB_COUNT="$TEST_TMPDIR/stub-count" STUB_CODES="$STUB_CODES" \
      run guarded-append --run-dir "$GA_RUN" --record-file "$GA_FILE" --epoch 2 2>&1) || rc=$?
    assert_exit "an appender that exits $STUB_CODES gives $STUB_WANT" "$STUB_WANT" "$rc"
    if [[ -n "$STUB_TEXT" ]]; then
      assert_contains "and says how many rows landed: $STUB_CODES" "$OUT" "$STUB_TEXT"
    else
      assert_not_contains "and reports no missing row: $STUB_CODES" "$OUT" "appended"
    fi
    [[ "$STUB_WANT" -ne 3 ]] || assert_not_contains "and a superseded run is never told to rerun: $STUB_CODES" "$OUT" "rerun"
    assert_eq "and stops at a failed row, not at a fenced one: $STUB_CODES" "$STUB_CALLS" "$(cat "$TEST_TMPDIR/stub-count")"
  done
  for GA_ADD in '"tier":["derived"]' '"tier":"Derived"' '"severity":" "'; do
    rc=0
    run guarded-append --run-dir "$GA_RUN" --record "{$GA_ADD,${GA_GOOD#\{}" --epoch 2 >/dev/null 2>&1 || rc=$?
    assert_exit "a finding the report could not place is refused: $GA_ADD" 4 "$rc"
  done
  for GA_LIST in skipped suppressed inventory; do
    rc=0
    OUT=$(run validate-record --record "{\"record\":\"terminator\",\"$GA_LIST\":\"none\"}" 2>&1) || rc=$?
    assert_exit "a terminator whose $GA_LIST is not a list is refused" 4 "$rc"
    assert_contains "and for that reason: $GA_LIST" "$OUT" "$GA_LIST must be a list"
  done
  rc=0
  OUT=$(run validate-record --record $'{"record":"note",\r"note_id":"n1"}' 2>&1) || rc=$?
  assert_exit "a carriage return inside a record is refused" 4 "$rc"
  assert_contains "since assembly would read it as two lines" "$OUT" "a single line"

  GA_BYTES_BEFORE=$(wc -c <"$GA_PARTIAL" | tr -d ' ')
  GA_LINES_BEFORE=$(wc -l <"$GA_PARTIAL" | tr -d ' ')
  GA_REJECT_CASES=(
    "null identity:$GA_BAD"
    "an anchor outside the grammar:$(with_attempt "$(mk_anchor_record 'e:garbage')")"
    'a finding_id disagreeing with its constituents:{"record":"finding","attempt":{"lane":"skills","ordinal":1},"identity":{"check":"p/s/c","claim":"claim.one","pairwise":false,"sites":[{"surface":"a.md","anchor":"s:"}]},"finding_id/v1":"deadbeefdeadbeef"}'
  )
  GA_REJECT_TEXT=("identity was absent or null" "an anchor is" "disagrees with its own constituents")
  for GA_CASE in "${GA_REJECT_CASES[@]}"; do
    GA_LABEL="${GA_CASE%%:*}"
    GA_REJECT="${GA_CASE#*:}"
    rc=0
    OUT=$(run guarded-append --run-dir "$GA_RUN" --record "$GA_REJECT" --epoch 2 2>&1) || rc=$?
    assert_exit "$GA_LABEL is refused with exit 4 against a non-empty partial" 4 "$rc"
    assert_contains "and for that reason: $GA_LABEL" "$OUT" "${GA_REJECT_TEXT[0]}"
    GA_REJECT_TEXT=("${GA_REJECT_TEXT[@]:1}")
  done
  assert_eq "and the partial is unchanged in bytes" \
    "$GA_BYTES_BEFORE" "$(wc -c <"$GA_PARTIAL" | tr -d ' ')"
  assert_eq "and unchanged in lines" \
    "$GA_LINES_BEFORE" "$(wc -l <"$GA_PARTIAL" | tr -d ' ')"

  rc=0
  OUT=$(run guarded-append --run-dir "$GA_RUN" --record "$GA_GOOD" --epoch 1 2>&1 >/dev/null) || rc=$?
  assert_exit "a fenced append exits 3 through the guard, not 0" 3 "$rc"
  assert_contains "and the fence is still said in words" "$OUT" "FENCED"
  assert_eq "the fenced row went to the writer's own epoch file" "$GA_GOOD" \
    "$(cat "$GA_RUN/findings.partial.1.jsonl" 2>/dev/null)"

  printf '%s\n%s\n' "$GA_GOOD" "$GA_QUOTE" >"$GA_FILE"
  rc=0
  run guarded-append --run-dir "$GA_RUN" --record-file "$GA_FILE" --epoch 1 >/dev/null 2>&1 || rc=$?
  assert_exit "a fenced record file exits 3" 3 "$rc"
  assert_eq "with every row in the writer's own epoch file" "$(printf '%s\n' "$GA_GOOD" "$GA_GOOD" "$GA_QUOTE")" \
    "$(cat "$GA_RUN/findings.partial.1.jsonl")"

  rc=0
  run guarded-append --run-dir "$TEST_TMPDIR/no-such-run" --record "$GA_GOOD" --epoch 2 \
    >/dev/null 2>&1 || rc=$?
  assert_ne "an appender refusal is not swallowed" 0 "$rc"
  rc=0
  run guarded-append --run-dir "$GA_RUN" --epoch 2 >/dev/null 2>&1 || rc=$?
  assert_exit "guarded-append without --record exits 2" 2 "$rc"
fi

rc=0
run >/dev/null 2>&1 || rc=$?
assert_exit "no command exits 2" 2 "$rc"
rc=0
run nonsense >/dev/null 2>&1 || rc=$?
assert_exit "an unknown command exits 2" 2 "$rc"
rc=0
run finding-id --check p/s/c --claim claim.one >/dev/null 2>&1 || rc=$?
assert_exit "finding-id with no site exits 2" 2 "$rc"
rc=0
run finding-id --check p/s/c --claim claim.one --site 'no-equals-sign' >/dev/null 2>&1 || rc=$?
assert_exit "a --site that is not <surface>=<anchor> exits 2" 2 "$rc"
QUOTED_DIR="$TEST_TMPDIR/quoted"
mkdir -p "$QUOTED_DIR"
# shellcheck disable=SC2016 # the commands are text that must not run
QUOTED='run it'"'"'; touch PWNED; "$(touch PWNED)" `touch PWNED`'
printf '%s\n' "$QUOTED" >"$QUOTED_DIR/text"
in_quoted() { (cd "$QUOTED_DIR" && bash "$SCRIPT" "$@"); }
assert_eq "an excerpt read from a file normalizes as the typed one" \
  "$(run normalize --excerpt "$QUOTED")" "$(in_quoted normalize --excerpt-file text)"
assert_eq "an excerpt and a heading path read from files give the typed ones' anchor" \
  "$(run anchor --excerpt "$QUOTED" --heading-path "$QUOTED")" "$(in_quoted anchor --excerpt-file text --heading-path-file text)"
assert_ne "and the heading path counts" \
  "$(run anchor --excerpt "$QUOTED")" "$(in_quoted anchor --excerpt-file text --heading-path-file text)"
assert_eq "a claim read from a file gives the typed one's id" \
  "$(run finding-id --check p/s/c --claim "$QUOTED" --site a.md=s:)" "$(in_quoted finding-id --check p/s/c --claim-file text --site a.md=s:)"
assert_eq "and the typed one's group" \
  "$(run group-id --check p/s/c --claim "$QUOTED")" "$(in_quoted group-id --check p/s/c --claim-file text)"
assert_eq "no command in the text ran" "text" "$(ls "$QUOTED_DIR")"
for SUB in "normalize --excerpt-file" "anchor --excerpt-file" "anchor --excerpt x --heading-path-file" \
  "finding-id --check p/s/c --site a.md=s: --claim-file" "group-id --check p/s/c --claim-file"; do
  rc=0
  # shellcheck disable=SC2086 # the subcommand and its options are separate words
  OUT=$(run $SUB "$QUOTED_DIR/absent" 2>&1) || rc=$?
  assert_exit "an absent file exits 2: $SUB" 2 "$rc"
  assert_contains "and is named: $SUB" "$OUT" "$QUOTED_DIR/absent"
done

rc=0
run --help >/dev/null 2>&1 || rc=$?
assert_exit "--help exits 0" 0 "$rc"

report_and_exit
