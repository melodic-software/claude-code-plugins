#!/usr/bin/env bash
# test-scope: plugins/coupling/skills/reduce/scripts/repo_specs.py
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$SCRIPT_DIR"
while [[ -n "$REPO_ROOT" && ! -f "$REPO_ROOT/.claude-plugin/marketplace.json" ]]; do REPO_ROOT="${REPO_ROOT%/*}"; done

host_path() { cygpath -m "$1" 2>/dev/null || printf '%s' "$1"; }
SCRIPT="$(host_path "$SCRIPT_DIR/cross-repo-cochange.py")"
SCHEMA="$(host_path "$REPO_ROOT/docs/contracts/candidate-handoff/candidate-handoff.schema.json")"

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

FAILED=0
CASE_NUM=0
# shellcheck source=test-helpers.sh
source "$SCRIPT_DIR/test-helpers.sh"

if ! python3 -c '' >/dev/null 2>&1; then
  echo "SKIP: python3 not installed" >&2
  exit 0
fi

ccc() { MSYS_NO_PATHCONV=1 python3 "$SCRIPT" "$@"; }
NOW=$(date +%s)
DAY=86400
HOUR=3600

new_repo() {
  local fx="$TEST_TMPDIR/$1"
  mkdir -p "$fx"
  git -C "$fx" init -q
  git -C "$fx" config commit.gpgsign false
  git -C "$fx" remote add origin "https://github.com/acme/$1.git"
  printf '%s' "$fx"
}
commit_at() {
  local fx="$1" when="$2" who="$3" msg="$4" file="${5:-notes.txt}"
  printf '%s %s\n' "$when" "$msg" >>"$fx/$file"
  git -C "$fx" add -A
  GIT_AUTHOR_NAME="$who" GIT_AUTHOR_EMAIL="$who@example.com" \
    GIT_COMMITTER_NAME="$who" GIT_COMMITTER_EMAIL="$who@example.com" \
    GIT_AUTHOR_DATE="@$when +0000" GIT_COMMITTER_DATE="@$when +0000" \
    git -C "$fx" commit -qm "$msg"
}
row() { printf '%s\n' "$2" | awk -F'\t' -v k="$1" '$1 == k' || true; }
paths() {
  local p out=()
  for p in "$@"; do out+=("$(host_path "$p")"); done
  printf '%s\n' "${out[@]}"
}

API=$(new_repo api)
WEB=$(new_repo web)
OPS=$(new_repo ops)
for i in 1 2 3 4 5 6; do
  t=$((NOW - i * 12 * DAY))
  commit_at "$API" "$t" alice "api change $i"
  if ((i == 3)); then
    commit_at "$WEB" $((t + 2 * HOUR)) alice "bump api pin to 1.$i.0" package-lock.json
    commit_at "$API" $((t + HOUR)) alice "release 1.$i.0" package-lock.json
  else
    commit_at "$WEB" $((t + 2 * HOUR)) alice "web change $i"
  fi
  commit_at "$OPS" $((t + 6 * DAY)) alice "ops change $i"
done

mapfile -t ARGS < <(paths "$API" "$WEB" "$OPS")
OUT=$(ccc "${ARGS[@]}")
assert_exit "W1: three repos exit 0" 0 $?
CO=$(row cochange "$OUT")
assert_contains "W2: same author within 48h is a co-change pair" "$CO" $'cochange\tacme/api\tacme/web\t7\t6\t6\t1.00'
assert_not_contains "W3: commits 6 days apart are not co-change" "$CO" "acme/ops"
assert_contains "W4: lockstep pin bump counted" "$CO" $'\t0\t1'
assert_contains "W5: ref row names the HEAD fallback" "$OUT" $'ref\tacme/api\tHEAD'

OUT=$(ccc --window-hours 1 "${ARGS[@]}")
assert_not_contains "W6: --window-hours 1 drops the 2-hour pair" "$(row cochange "$OUT")" "acme/web"
assert_contains "W7: the dropped pair is a below row" "$(row below "$OUT")" $'below\tacme/api\tacme/web'

OUT=$(ccc --min-commits 7 "${ARGS[@]}")
assert_not_contains "T1: --min-commits above a side's count suppresses the pair" "$(row cochange "$OUT")" "acme/web"
OUT=$(ccc --min-coupling 1.01 "${ARGS[@]}" 2>/dev/null)
assert_exit "T2: --min-coupling above 1.0 is a usage error" 2 $?

TA=$(new_repo tracker-a)
TB=$(new_repo tracker-b)
for i in 1 2 3 4 5; do
  t=$((NOW - i * 10 * DAY))
  if ((i <= 2)); then
    commit_at "$TA" "$t" bob "fix parser (acme/roadmap#$i)"
    commit_at "$TB" $((t + 5 * DAY)) carol "follow parser change, see https://github.com/acme/roadmap/issues/$i"
  elif ((i == 3)); then
    commit_at "$TA" "$t" bob "handle the edge case in #77"
    commit_at "$TB" $((t + 5 * DAY)) carol "adapt to acme/tracker-a#77"
  else
    commit_at "$TA" "$t" bob "unrelated a $i"
    commit_at "$TB" $((t + 5 * DAY)) carol "unrelated b $i"
  fi
done
mapfile -t TARGS < <(paths "$TA" "$TB")
OUT=$(ccc "${TARGS[@]}")
assert_contains "R1: shared issue tokens couple repos with no shared author" "$(row cochange "$OUT")" $'cochange\tacme/tracker-a\tacme/tracker-b\t5\t5\t3\t0.60\t3\t0'
OUT=$(ccc --min-coupling 0.9 "${TARGS[@]}")
assert_not_contains "R2: below --min-coupling is suppressed" "$(row cochange "$OUT")" "tracker"
assert_contains "R3: the suppressed pair is a below row" "$(row below "$OUT")" $'below\tacme/tracker-a\tacme/tracker-b'

BOT1=$(new_repo bot-a)
BOT2=$(new_repo bot-b)
for i in 1 2 3 4 5 6; do
  t=$((NOW - i * 12 * DAY))
  commit_at "$BOT1" "$t" 'dependabot[bot]' "bump dep $i"
  commit_at "$BOT2" $((t + HOUR)) 'dependabot[bot]' "bump dep $i"
  commit_at "$BOT1" $((t + 3 * DAY)) dave "a work $i"
  commit_at "$BOT2" $((t + 6 * DAY)) erin "b work $i"
done
mapfile -t BARGS < <(paths "$BOT1" "$BOT2")
OUT=$(ccc "${BARGS[@]}")
assert_not_contains "B1: bot co-change is excluded by default" "$(row cochange "$OUT")" "bot-a"
OUT=$(ccc --all-authors "${BARGS[@]}")
assert_contains "B2: --all-authors keeps bot co-change" "$(row cochange "$OUT")" $'cochange\tacme/bot-a\tacme/bot-b\t12\t12\t6\t0.50'
OUT=$(ccc --exclude-author '^alice' "${ARGS[@]}")
assert_not_contains "B3: --exclude-author drops a matching identity" "$(row cochange "$OUT")" "acme/web"

git clone -q --depth 1 "file://$API" "$TEST_TMPDIR/shallow" 2>/dev/null
git -C "$TEST_TMPDIR/shallow" remote set-url origin https://github.com/acme/api.git
mapfile -t SARGS < <(paths "$WEB" "$TEST_TMPDIR/shallow")
OUT=$(ccc "${SARGS[@]}")
assert_contains "S1: a shallow clone is a gap row" "$(row gap "$OUT")" $'gap\thistory-shallow\tacme/api'

ccc "$(host_path "$API")" >/dev/null 2>&1
assert_exit "E1: one repository is a usage error" 2 $?

OUT=$(cd "$WEB" && ccc "api=" "$(host_path "$API")" 2>/dev/null)
assert_exit "E2: empty path in label=path spec exits 2 with fewer than 2 readable repos" 2 $?
assert_contains "E3: empty path in label=path spec reports not-a-repository gap" "$(row gap "$OUT")" $'gap\tnot-a-repository\tapi\t'

printf 'a\n\xff\n' >"$TEST_TMPDIR/latin1.txt"
ERR=$(ccc --repos-from "$(host_path "$TEST_TMPDIR/latin1.txt")" 2>&1)
assert_exit "E4: a --repos-from file that is not UTF-8 exits 2" 2 $?
assert_not_contains "E4: no traceback" "$ERR" "Traceback"

CRED=$(new_repo cred-repo)
git -C "$CRED" remote set-url origin "https://ghp_secret@git.example.com/repo.git"
commit_at "$CRED" $((NOW - DAY)) alice "cred change 1"
SCP=$(new_repo scp-repo)
git -C "$SCP" remote set-url origin "ghp_scpsecret@git.example.com:repo.git"
commit_at "$SCP" $((NOW - DAY)) alice "scp change 1"
OUT=$(ccc "$(host_path "$CRED")" "$(host_path "$SCP")")
assert_exit "U1: credentialed remotes exit 0" 0 $?
assert_not_contains "U2: credentialed single-segment URL never emits token" "$OUT" "ghp_secret"
assert_contains "U3: credentialed single-segment URL strips userinfo from label" "$OUT" $'ref\tgit.example.com/repo\tHEAD'
assert_not_contains "U4: SCP-style remote never emits userinfo" "$OUT" "ghp_scpsecret"
assert_contains "U5: single-segment SCP-style remote falls back to folder name" "$OUT" $'ref\tscp-repo\tHEAD'

snapshot() {
  local r
  for r in "$@"; do
    find "$r" -type f -exec cksum {} + | sort
  done
}
BEFORE=$(snapshot "$API" "$WEB" "$OPS" "$TA" "$TB" "$TEST_TMPDIR/shallow")
mapfile -t ALL < <(paths "$API" "$WEB" "$OPS" "$TA" "$TB")
J_OK=$(ccc --json --unattended "${ALL[@]}")
assert_exit "J1: --json exits 0" 0 $?
J_PARTIAL=$(ccc --json --unattended "${SARGS[@]}")
J_GAP=$(ccc --json --unattended "${SARGS[0]}" "$(host_path "$TEST_TMPDIR/missing")")
assert_exit "J2: --json with fewer than 2 readable repos still prints an envelope and exits 0" 0 $?
AFTER=$(snapshot "$API" "$WEB" "$OPS" "$TA" "$TB" "$TEST_TMPDIR/shallow")
assert_eq "J3: no repository changes under any run" "$BEFORE" "$AFTER"

JCHECK=$(
  python3 - "$SCHEMA" "$J_OK" "$J_PARTIAL" "$J_GAP" <<'PY'
import json, re, sys
schema = json.load(open(sys.argv[1], encoding="utf-8"))
docs = [json.loads(s) for s in sys.argv[2:]]
try:
    import jsonschema
except ImportError:
    jsonschema = None
for doc in docs:
    if jsonschema is not None:
        jsonschema.validate(doc, schema)
ok, partial, gap = docs
assert ok["status"] == "ok", ok["status"]
assert isinstance(ok["elapsed_ms"], int) and not isinstance(ok["elapsed_ms"], bool) and ok["elapsed_ms"] >= 0, ok["elapsed_ms"]
assert ok["producer"] == {"plugin": "coupling", "skill": "reduce", "script": "skills/reduce/scripts/cross-repo-cochange.py"}
ids = {c["id"] for c in ok["candidates"]}
assert ids == {"cross-repo-cochange:acme/api+acme/web", "cross-repo-cochange:acme/tracker-a+acme/tracker-b"}, ids
for c in ok["candidates"]:
    assert c["rung"] == 2 and c["human_gated"] is True, c
    assert c["dimension"] == "cross-repo-cochange", c
tracker = next(c for c in ok["candidates"] if "tracker" in c["id"])
assert tracker["metrics"]["shared_refs"] == 3 and tracker["metrics"]["coupling"] == 0.6, tracker
assert tracker["confidence"] == "medium-high", tracker
assert partial["status"] == "partial" and partial["gaps"][0]["code"] == "history-shallow", partial
assert gap["status"] == "gap" and gap["candidates"] == [], gap
text = json.dumps(docs).lower()
named = re.search(r"(?<![a-z])(alice|bob|carol|dave|erin)(?![a-z])|example\.com", text)
assert named is None, named
print("ok")
PY
)
assert_eq "J4: envelopes are schema-valid and name no person" "ok" "$JCHECK"

echo
echo "cross-repo-cochange.test.sh: $((CASE_NUM - FAILED)) passed, $FAILED failed"
if [[ "$FAILED" -gt 0 ]]; then
  echo "cross-repo-cochange.test.sh: $FAILED of $CASE_NUM FAILED" >&2
  exit 1
fi
echo "cross-repo-cochange.test.sh: all $CASE_NUM passed"
