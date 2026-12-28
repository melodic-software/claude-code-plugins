#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=../lib/test-ok-fail.sh
source "$HOOK_DIR/../lib/test-ok-fail.sh"

judge_lib() { bash -c 'source "$1/scanner-run.sh" && source "$1/judge-lib.sh" && eval "$2"' _ "$HOOK_DIR" "$1"; }

rule="$(judge_lib 'judge::read_rule r "/tmp/a*b[c]?"; printf %s "$r"')"
assert_contains "read rule escapes glob characters in the directory" "$rule" 'Read(//tmp/a\*b\[c\]\?/**)'

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/plugin/hooks" "$TMP/repo"
printf '## 1. Rules\n' >"$TMP/plugin/hooks/test-judge-prompt.md"
git -C "$TMP/repo" init -q
printf 'test\n' >"$TMP/repo/a.test.sh"
export TMP
judge_lib 'HOOK_DIR="$TMP/plugin/hooks" DATA="$TMP/data" PKEY=p SID=s TPATH="$TMP/none"
  TEST_JUDGE_CMD="$TMP/judge-was-started"
  judge::run "$(jq -cn --arg f "$TMP/repo/a.test.sh" "{file: \$f, repo: \"\", owner: \"\", writers: []}")" "k1 1 1-1 a" 5 ""' >/dev/null 2>&1
assert_contains "without its jq program the judge does not run and the attempt names the file" \
  "$(cat "$TMP/data/attempts/k1" 2>/dev/null)" \
  "cannot read $TMP/plugin/hooks/judge-verdicts.jq, so the judge did not run; reinstall the testing plugin"

cp "$HOOK_DIR/judge-verdicts.jq" "$TMP/plugin/hooks/"
printf '#!/usr/bin/env bash\ncat >"$TMP/prompt"\n' >"$TMP/judge-stub.sh"
chmod +x "$TMP/judge-stub.sh"
judge_limit_line() {
  rm -f "$TMP/prompt"
  BLOCKS="$1" judge_lib 'HOOK_DIR="$TMP/plugin/hooks" DATA="$TMP/data" PKEY=p SID=s TPATH="$TMP/none"
    TEST_JUDGE_CMD="$TMP/judge-stub.sh"
    judge::run "$(jq -cn --arg f "$TMP/repo/a.test.sh" "{file: \$f, repo: \"\", owner: \"\", writers: []}")" \
      "$(for ((i = 1; i <= BLOCKS; i++)); do echo "limit$i $i 1-1 t$i"; done)" "$JUDGE_RUN_TIMEOUT" ""' >/dev/null 2>&1
  grep '^Time and budget limit: ' "$TMP/prompt"
}
span() {
  jq -Rr 'capture("started_at=(?<a>[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:]{8}Z), deadline_at=(?<b>[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:]{8}Z) ")
    | (.b | fromdateiso8601) - (.a | fromdateiso8601)' <<<"$1"
}
limit="$(TEST_JUDGE_RUN_TIMEOUT=20 judge_limit_line 1)"
assert_contains "the judge prompt states ISO-8601 times that span the ceiling" "span=$(span "$limit")." "span=20."
assert_contains "one block gets the ceiling and the smallest spend cap" "$limit" '(20s ceiling, $0.90 spend cap for 1 block(s))'
assert_contains "ten blocks stay on that cap" "$(TEST_JUDGE_RUN_TIMEOUT=20 judge_limit_line 10)" '$0.90 spend cap for 10 block(s)'
assert_contains "an eleventh block raises the cap by one step" "$(TEST_JUDGE_RUN_TIMEOUT=20 judge_limit_line 11)" \
  '$1.80 spend cap for 11 block(s)'
for bad in "" -5 9999999 1h; do
  limit="$(TEST_JUDGE_RUN_TIMEOUT="$bad" judge_limit_line 1)"
  assert_contains "an unusable ceiling '$bad' falls back to 150 s, in the text and in the deadline" \
    "$limit span=$(span "$limit")." "(150s ceiling, "
  assert_contains "the deadline for ceiling '$bad' is 150 s away" "span=$(span "$limit")." "span=150."
done

mkdir -p "$TMP/repo/config"
printf '#!/usr/bin/env bash\nexit 0\n' >"$TMP/plugin/hooks/s.sh"
chmod +x "$TMP/plugin/hooks/s.sh"
printf 'judge: v1\n' >"$TMP/repo/config/testing.yaml"
k1="$(judge_lib 'HOOK_DIR="$TMP/plugin/hooks" DATA="$TMP/data" SCANNER="$TMP/plugin/hooks/s.sh" JUDGE_SCAN_TIMEOUT=5
  mkdir -p "$DATA/derive"
  judge::derive "$(jq -cn --arg f "$TMP/repo/a.test.sh" "{file: \$f, whole: 0, base_ok: 0, lines: [], names: []}")" >/dev/null 2>&1 || true
  ls "$DATA/derive" 2>/dev/null | head -n1')"
rm -rf "$TMP/data/derive"
printf 'judge: v2\n' >"$TMP/repo/config/testing.yaml"
k2="$(judge_lib 'HOOK_DIR="$TMP/plugin/hooks" DATA="$TMP/data" SCANNER="$TMP/plugin/hooks/s.sh" JUDGE_SCAN_TIMEOUT=5
  mkdir -p "$DATA/derive"
  judge::derive "$(jq -cn --arg f "$TMP/repo/a.test.sh" "{file: \$f, whole: 0, base_ok: 0, lines: [], names: []}")" >/dev/null 2>&1 || true
  ls "$DATA/derive" 2>/dev/null | head -n1')"
if [[ -n "$k1" && -n "$k2" && "$k1" != "$k2" ]]; then
  PASS=$((PASS + 1))
  printf 'PASS: config/testing.yaml is hashed into the derive cache key\n'
else
  FAIL=$((FAIL + 1))
  printf 'FAIL: config/testing.yaml cache keys did not differ (k1=%s k2=%s)\n' "$k1" "$k2"
fi

echo
echo "$PASS passed, $FAIL failed"
((FAIL == 0))
