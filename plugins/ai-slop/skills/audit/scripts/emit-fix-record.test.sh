#!/usr/bin/env bash
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REC="$SCRIPT_DIR/emit-fix-record.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=lib/test-helpers.sh
source "$SCRIPT_DIR/lib/test-helpers.sh"
assert_eq() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "$2" "$3"; fi
}
sha12() { { sha256sum "$1" 2>/dev/null || shasum -a 256 "$1"; } | cut -c1-12; }

subtracted() {
  local cand="$1" rec="$2" name digest
  name="$(basename "$cand")"
  digest="$(sha12 "$cand")"
  awk -v n="$name" -v d="$digest" '
    /^  - name: / { cur = substr($0, 11); next }
    /^    sha256: / { if (cur == n && tolower(substr($0, 13, 12)) == d) hit = 1 }
    END { exit hit ? 0 : 1 }
  ' "$rec"
}

REPO="$TEST_TMPDIR/repo"
HOME_DIR="$REPO/.work/reviews/fix-x"
mkdir -p "$REPO" "$HOME_DIR"
git -C "$REPO" init -q -b fix/x
FA="$HOME_DIR/20260101T000000Z-ai-slop.md"
FB="$HOME_DIR/20260101T000100Z-ai-slop.md"
printf -- '---\ntype: review-findings\ndate: 2026-01-01T00:00:00Z\nbranch: fix/x\n---\n\n## Findings\n\n| a |\n' >"$FA"
printf -- '---\ntype: review-findings\ndate: 2026-01-01T00:01:00Z\nbranch: fix/x\n---\n\n## Findings\n\n| b |\n' >"$FB"

R1="$(cd "$REPO" && bash "$REC" --out-dir "$HOME_DIR" --consumed "$FA")"
rc=$?
assert_eq "exit 0 on success" "0" "$rc"
if [[ -f "$R1" ]]; then pass "prints the path of an existing file"; else fail "record exists" "file" "$R1"; fi
assert_eq "record lives in the findings home" "$HOME_DIR" "$(dirname "$R1")"
assert_eq "type is fix-pass-record" "type: fix-pass-record" "$(sed -n 2p "$R1")"
assert_eq "branch is the current branch" "branch: fix/x" "$(sed -n 4p "$R1")"
assert_contains "source-findings is a block sequence" "$(cat "$R1")" "source-findings:
  - name: 20260101T000000Z-ai-slop.md
    sha256: $(sha12 "$FA")"
assert_eq "digest is 12 lowercase hex" "1" "$(grep -cE '^    sha256: [0-9a-f]{12}$' "$R1")"
BASE="$(basename "$R1")"
assert_eq "file name digest equals the record's own digest" "$(sha12 "$R1")" "$(printf '%s' "$BASE" | sed -E 's/.*-fix-pass-applied-([0-9a-f]{12})\.md$/\1/')"
assert_contains "empty Not applied renders (none)" "$(cat "$R1")" "recover by re-running the source producer

(none)"
assert_contains "Consumed line names the file" "$(cat "$R1")" "- Consumed (1 files): 20260101T000000Z-ai-slop.md"
if subtracted "$FA" "$R1"; then pass "consumed file is subtracted (name + digest match)"; else fail "subtraction" "subtracted" "kept"; fi
if subtracted "$FB" "$R1"; then fail "unnamed file stays in the set" "kept" "subtracted"; else pass "unnamed file stays in the set"; fi

cp "$FA" "$TEST_TMPDIR/orig.md"
printf '| new row |\n' >>"$FA"
if subtracted "$FA" "$R1"; then fail "same name, new content stays" "kept" "subtracted"; else pass "same name, new content stays"; fi
cp "$TEST_TMPDIR/orig.md" "$FA"

NA="$TEST_TMPDIR/na.txt"
printf '| a.md:3 | em dash | reverted: meaning loss | 20260101T000000Z-ai-slop.md |\n' >"$NA"
R2="$(cd "$TEST_TMPDIR" && bash "$REC" --out-dir "$HOME_DIR" --consumed "$FA" --consumed "$FB" --branch other/b --rows 7 --outcome '`/ai-slop:audit fix` → 6 fixed, 1 reverted' --not-applied-rows "$NA")"
assert_eq "explicit --branch wins" "branch: other/b" "$(sed -n 4p "$R2")"

for pair in 'true|"true"' '123|"123"' '#topic|"#topic"' 'a: b|"a: b"'; do
  RB="$(cd "$TEST_TMPDIR" && bash "$REC" --out-dir "$HOME_DIR" --consumed "$FA" --branch "${pair%%|*}")"
  assert_eq "branch ${pair%%|*} is quoted" "branch: ${pair#*|}" "$(sed -n 4p "$RB")"
done
assert_eq "one entry per consumed file" "2" "$(grep -c '^  - name: ' "$R2")"
assert_contains "Not applied table carries the row" "$(cat "$R2")" "| Location | Finding | Why not applied | Source file |"
assert_contains "Not applied row is copied through" "$(cat "$R2")" "reverted: meaning loss"
# shellcheck disable=SC2016
assert_contains "Producer-owned line carries rows and outcome" "$(cat "$R2")" '- Producer-owned (7): `/ai-slop:audit fix` → 6 fixed, 1 reverted'
if subtracted "$FA" "$R2" && subtracted "$FB" "$R2"; then pass "both consumed files match their entries"; else fail "two-file subtraction" "both" "not both"; fi

sum1="$(sha12 "$R1")"
R3="$(cd "$REPO" && bash "$REC" --out-dir "$HOME_DIR" --consumed "$FA")"
if [[ -f "$R1" && "$(sha12 "$R1")" == "$sum1" ]]; then pass "first record is untouched by a second run"; else fail "first record intact" "$sum1" "changed or gone"; fi
if [[ -f "$R3" ]]; then pass "second run wrote its own record"; else fail "second record exists" "file" "$R3"; fi
assert_eq "no stray staging file in the findings home" "0" "$(find "$HOME_DIR" -name 'tmp.*' | wc -l | tr -d ' ')"

if [[ "$(uname -s)" != MINGW* && "$(uname -s)" != MSYS* ]]; then
  FS="$HOME_DIR/back\\-name.md"
  cp "$FA" "$FS"
  RS="$(cd "$REPO" && bash "$REC" --out-dir "$HOME_DIR" --consumed "$FS")"
  assert_contains "a file name with a backslash keeps its digest" "$(cat "$RS")" "sha256: $(sha12 "$FA")"
fi
mkdir -p "$TEST_TMPDIR/no-digest"
for tool in sha256sum shasum; do
  cat >"$TEST_TMPDIR/no-digest/$tool" <<'EOF'
#!/usr/bin/env bash
[[ "${!#}" != *-ai-slop.md ]] || exit 127
printf '0123456789abcdef  %s\n' "${!#}"
EOF
  chmod +x "$TEST_TMPDIR/no-digest/$tool"
done
no_digest_err="$(cd "$REPO" && PATH="$TEST_TMPDIR/no-digest:$PATH" bash "$REC" --out-dir "$TEST_TMPDIR/no-digest/home" --consumed "$FA" 2>&1 >/dev/null)"
assert_eq "a consumed file without a digest fails the run" "1" "$?"
assert_contains "the failure names the script and the file" "$no_digest_err" "emit-fix-record.sh: cannot hash $FA"
if [[ -e "$TEST_TMPDIR/no-digest/home" ]]; then fail "no record without a digest" "no findings home" "created"; else pass "no record without a digest"; fi

(cd "$REPO" && bash "$REC" --out-dir "$HOME_DIR" >/dev/null 2>&1)
assert_eq "no --consumed is a usage error" "2" "$?"
(cd "$REPO" && bash "$REC" --out-dir "$HOME_DIR" --consumed "$TEST_TMPDIR/missing.md" >/dev/null 2>&1)
assert_eq "missing consumed file is a usage error" "2" "$?"
(cd "$TEST_TMPDIR" && bash "$REC" --out-dir "$HOME_DIR" --consumed "$FA" >/dev/null 2>&1)
assert_eq "no branch and no git is a usage error" "2" "$?"
(cd "$REPO" && bash "$REC" --out-dir "$HOME_DIR" --consumed "$FA" --rows x >/dev/null 2>&1)
assert_eq "non-numeric --rows is a usage error" "2" "$?"

printf '%d cases, %d failed\n' "$CASE_NUM" "$FAILED"
[[ "$FAILED" -eq 0 ]]
