#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG GIT_INDEX_FILE
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

S="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/delivery-metrics.sh"
TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT
FAILED=0

pass() { printf 'PASS: %s\n' "$1"; }
fail() {
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n' "$*" >&2
}

for tool in git jq; do
  command -v "$tool" >/dev/null 2>&1 || {
    echo "SKIP: $tool not installed" >&2
    exit 0
  }
done

export GIT_AUTHOR_NAME="Ada Lovelace" GIT_AUTHOR_EMAIL="ada@person.example"
export GIT_COMMITTER_NAME="Grace Hopper" GIT_COMMITTER_EMAIL="grace@person.example"
R="$TMP/repo"
H=3600
T0=1767571200

git_in() { git -C "$1" -c commit.gpgsign=false -c core.hooksPath=/dev/null "${@:2}"; }
g() { git_in "$R" "$@"; }
at() {
  local a=$((T0 + $1 * H)) c=$((T0 + $2 * H))
  shift 2
  GIT_AUTHOR_DATE="$a +0000" GIT_COMMITTER_DATE="$c +0000" g "$@" >/dev/null || {
    echo "fixture: git $* failed" >&2
    exit 1
  }
}
change() {
  printf '%s\n' "$3" >"$R/$3"
  g add -- "$3"
  at "$1" "$2" commit -q -m "$4" "${@:5}"
}
sha() { g rev-parse "$1"; }

mkdir -p "$R"
git init -q -b main "$R"
change -240 -240 root.txt "chore: root"

g checkout -q -b feat-a
change 0 0 a1.txt "feat: a1"
change 2 2 a2.txt "feat: a2"
A2="$(sha HEAD)"
g checkout -q main
at 10 10 merge -q --no-ff --no-edit feat-a

change 24 28 b.txt "fix: b"
B="$(sha HEAD)"

g checkout -q -b feat-c
change 48 48 c1.txt "feat: c1"
g checkout -q main
at 54 54 merge -q --no-ff --no-edit feat-c
at 55 56 revert --no-edit -m 1 HEAD

change 168 170 d.txt "feat: d"
change 192 195 e.txt "feat: e"
g rm -q -- e.txt
at 201 204 commit -q -m 'Revert "feat: e"'
at 216 216 revert --no-edit "$A2"
at 360 360 revert --no-edit "$B"

change 672 672 f.txt "feat: f"
F="$(sha HEAD)"
g checkout -q -b revert-f
at 673 673 revert --no-edit "$F"
g checkout -q main
at 677 677 merge -q --no-ff --no-edit revert-f

change 1008 1008 g.txt "feat: g"
g checkout -q -b revert-g
g rm -q -- g.txt
at 1010 1010 commit -q -m 'Revert "feat: g"'
g checkout -q main
at 1012 1012 merge -q --no-ff --no-edit revert-g
g checkout -q -b wip
change 1014 1014 wip.txt "wip"
WIP="$(sha HEAD)"
g checkout -q main
change 1020 1020 s.txt "feat: s" -m "* Revert \"wip\"" -m "This reverts commit $WIP."

change 1680 1680 p.txt "feat: p (#101)"
change 1682 1682 rp.txt "revert(p): undo p (#102)" -m "- Reverts #101."
change 1704 1704 q.txt "feat: q (#103)"
change 1706 1706 rq.txt "revert(q): drop q (#103 broke it) (#104)"
change 1728 1728 u.txt "feat: u (#105)"
change 1730 1730 ru.txt "revert(u): drop u (#106)" -m "Reverts example-org/example-repo#105"
change 1752 1752 v.txt "feat: v (#107)"
change 1754 1754 rv.txt "revert: feat: v (#108)"
change 1776 1776 x.txt "feat: x"
change 1778 1778 rx.txt "revert(x): undo \"feat: x\" (#110)"
change 1800 1800 y.txt "feat: y (#111)"
Y="$(sha HEAD)"
change 1802 1802 ry.txt "revert(y): drop y (#112)" -m "This reverts commit $Y."
change 1824 1824 w.txt "feat: w (#113)"
change 1826 1826 rw.txt "revert(w): restore the old w text (#114)" -m "#113: the cut this reverts, named in prose only."
change 1848 1848 z.txt "feat: z (#115)"
change 1872 1872 rz.txt "revert(z): drop z (#116)" -m "Reverts #115."
change 1896 1896 k.txt "feat: k (#117)"
K="$(sha HEAD)"
change 1920 1920 rk.txt "revert(k): drop k (#118)" -m "This reverts commit $K."

report() { bash "$S" --repo "$R" --branch main --since "$1" --until "$2" "${@:3}"; }
run() { report 2026-01-05 2026-01-18 "$@"; }

if OUT="$(run)"; then
  pass "report exits 0"
else
  fail "report exited non-zero"
  OUT='{}'
fi
WINDOW_OUT="$OUT"

expect() {
  local got
  got="$(jq -c "$2" <<<"$OUT" 2>&1)"
  if [[ "$got" == "$3" ]]; then pass "$1"; else fail "$1: expected $3, got $got"; fi
}

expect "deploy signal" '.deploy_signal' '"merge-to-default-branch"'
expect "window" '[.since, .until]' '["2026-01-05","2026-01-18"]'
expect "deployment frequency: window count" '.totals.deployments' '8'
expect "deployment frequency: per week" '.totals.deployments_per_week' '4'
expect "change lead time: window median" '.totals.change_lead_time_hours_median' '3'
expect "change fail rate: window" '.totals.change_fail_rate' '0.5'
expect "failed deployments: window" '.totals.failed_deployments' '4'
expect "recovery time: window median" '.totals.failed_deployment_recovery_time_hours_median' '107.5'
expect "rework rate: window" '.totals.deployment_rework_rate' '0.375'
expect "trend periods" '[.trend[].period]' '["2026-01-05","2026-01-12"]'
expect "week 1 deployment frequency" '.trend[0].deployments' '4'
expect "week 1 change lead time" '.trend[0].change_lead_time_hours_median' '5'
expect "week 1 change fail rate" '.trend[0].change_fail_rate' '0.75'
expect "week 1 recovery time" '.trend[0].failed_deployment_recovery_time_hours_median' '206'
expect "week 1 rework rate" '.trend[0].deployment_rework_rate' '0.25'
expect "week 2 deployment frequency" '.trend[1].deployments' '4'
expect "week 2 change lead time" '.trend[1].change_lead_time_hours_median' '2.5'
expect "week 2 change fail rate" '.trend[1].change_fail_rate' '0.25'
expect "week 2 recovery time" '.trend[1].failed_deployment_recovery_time_hours_median' '9'
expect "week 2 rework rate" '.trend[1].deployment_rework_rate' '0.5'

if grep -Eqi 'ada|lovelace|grace|hopper|person\.example' <<<"$OUT"; then
  fail "output names a person"
else
  pass "output names no person"
fi

OUT="$(run --bucket month)" || fail "month report exited non-zero"
expect "month bucket: one period" '[.trend[] | {period, deployments}]' '[{"period":"2026-01","deployments":8}]'

OUT="$(report 2026-02-02 2026-02-08)" || fail "merged-revert window exited non-zero"
expect "revert landed through a merge commit" \
  '.totals | [.deployments, .change_lead_time_hours_median, .change_fail_rate, .failed_deployment_recovery_time_hours_median, .deployment_rework_rate]' \
  '[2,2,0.5,5,0.5]'

OUT="$(report 2026-02-16 2026-02-22)" || fail "merged subject-revert window exited non-zero"
expect "subject-only revert landed through a merge; squash naming a branch-only commit" \
  '.totals | [.deployments, .change_lead_time_hours_median, .failed_deployments, .failed_deployment_recovery_time_hours_median, .rework_deployments]' \
  '[3,0,1,4,1]'

REVERT_FIELDS='.totals | [.deployments, .failed_deployments, .rework_deployments, .unresolved_reverts, .failed_deployment_recovery_time_hours_median]'
revert_case() {
  OUT="$(report "$2" "$2")" || fail "$1: report exited non-zero"
  expect "$1" "$REVERT_FIELDS" "$3"
}
revert_case "revert squash resolved by a 'Reverts #n' body line" 2026-03-16 '[2,1,1,0,2]'
revert_case "revert squash resolved by a (#n) in its subject" 2026-03-17 '[2,1,1,0,2]'
revert_case "revert squash resolved by 'Reverts owner/repo#n'" 2026-03-18 '[2,1,1,0,2]'
revert_case "revert squash resolved by a matching subject" 2026-03-19 '[2,1,1,0,2]'
revert_case "revert squash resolved by a quoted subject" 2026-03-20 '[2,1,1,0,2]'
revert_case "revert squash resolved by a 'This reverts commit' line" 2026-03-21 '[2,1,1,0,2]'
revert_case "revert squash with no resolvable target is counted unresolved" 2026-03-22 '[2,0,1,1,null]'
revert_case "revert squash resolves a target landed before --since" 2026-03-24 '[1,0,1,0,null]'
revert_case "'This reverts commit' resolves a target landed before --since" 2026-03-26 '[1,0,1,0,null]'
OUT="$(report 2026-03-16 2026-03-22)" || fail "revert week exited non-zero"
SQUASH_OUT="$OUT"
expect "revert week: unresolved count in the trend row" '[.trend[] | .unresolved_reverts]' '[1]'

OUT="$WINDOW_OUT"
expect "git-form reverts all resolve" '.totals.unresolved_reverts' '0'
expect "mixed window: squash_same_timestamp_share is low" '.totals.squash_same_timestamp_share' '0.125'
expect "mixed window: no lead_time_caveat" '.lead_time_caveat' 'null'

OUT="$SQUASH_OUT"
expect "squash window: squash_same_timestamp_share is 1" '.totals.squash_same_timestamp_share' '1'
expect "squash window: lead_time_caveat is emitted" '(.lead_time_caveat | type == "string" and length > 0)' 'true'

OUT="$(report 2026-03-02 2026-03-08)" || fail "empty window exited non-zero"
expect "empty window: nothing to measure is null" \
  '[.totals.deployments, .totals.change_lead_time_hours_median, .totals.squash_same_timestamp_share, .totals.change_fail_rate, .lead_time_caveat]' '[0,null,null,null,null]'

OUT="$(run --json --unattended)" || fail "handoff ok exited non-zero"
expect "handoff ok: envelope version and producer" \
  '[.schema_version, .producer.plugin, .producer.skill, .status, (.gaps | length)]' \
  '["candidate-handoff/v1","work-items","measure-delivery","ok",0]'
expect "handoff ok: rung 2 candidates paired with counter-metrics" \
  '([.candidates[] | select(.rung == 2 and .human_gated == true and .dimension == "delivery-throughput" and (.metrics.change_fail_rate != null) and (.metrics.deployment_rework_rate != null))] | length) >= 1' \
  'true'
if grep -Eqi 'ada|lovelace|grace|hopper|person\.example' <<<"$OUT"; then
  fail "handoff output names a person"
else
  pass "handoff output names no person"
fi

OUT="$(report 2026-03-16 2026-03-22 --handoff-json --unattended)" || fail "handoff squash partial exited non-zero"
expect "handoff squash: partial status with squash-timestamps-collapsed gap" \
  '[.schema_version, .status, (.gaps | map(.code))]' \
  '["candidate-handoff/v1","partial",["squash-timestamps-collapsed"]]'

OUT="$(bash "$S" --repo "$R" --json --unattended)" || fail "handoff missing origin/HEAD exited non-zero"
expect "handoff missing origin/HEAD: gap status and exit 0" \
  '[.schema_version, .status, (.candidates | length), .gaps[0].code]' \
  '["candidate-handoff/v1","gap",0,"default-branch-unresolved"]'

NONGIT="$TMP/not-a-repo"
mkdir -p "$NONGIT"
OUT="$(bash "$S" --repo "$NONGIT" --json --unattended)" || fail "handoff non-git exited non-zero"
expect "handoff non-git: gap status and exit 0" \
  '[.schema_version, .status, (.candidates | length), .gaps[0].code]' \
  '["candidate-handoff/v1","gap",0,"not-a-repository"]'

NOJQ_BIN="$TMP/no-jq-bin"
mkdir -p "$NOJQ_BIN"
for tool in bash git date tr dirname iconv; do
  tpath="$(command -v "$tool" 2>/dev/null || true)"
  [[ -n "$tpath" ]] && ln -s "$tpath" "$NOJQ_BIN/$tool"
done
R_NOJQ="$TMP/repo-nojq"
mkdir -p "$R_NOJQ"
git init -q -b main "$R_NOJQ"
git -C "$R_NOJQ" remote add origin "https://github.com/acme/widgets.git"
OUT="$(PATH="$NOJQ_BIN" bash "$S" --repo "$R_NOJQ" --json --unattended)" || fail "handoff no-jq exited non-zero"
expect "handoff no-jq: emits valid candidate-handoff/v1 gap with shared repo identity" \
  '[.schema_version, .status, .repo, .gaps[0].code, .gaps[0].surface]' \
  '["candidate-handoff/v1","gap","acme/widgets","tool-missing","jq"]'

R_ODD="$TMP/repo-odd"
git init -q -b main "$R_ODD"
go() { git_in "$R_ODD" "$@"; }
go config log.showSignature true
export GIT_AUTHOR_DATE="$T0 +0000" GIT_COMMITTER_DATE="$T0 +0000"
go commit -q --allow-empty -m root
ROOT="$(go rev-parse HEAD)"
go commit -q --allow-empty --allow-empty-message -m ''
go commit -q --allow-empty -m $'fix: raw \x1e separator \x1f bytes'
SIGNED="$(printf 'tree %s\nparent %s\nauthor Ada <ada@person.example>\ncommitter Grace <grace@person.example> %s +0000\ngpgsig -----BEGIN SSH SIGNATURE-----\n AAAA\n -----END SSH SIGNATURE-----\n\nfeat: signed, no author date\n' \
  "$(go rev-parse 'HEAD^{tree}')" "$(go rev-parse HEAD)" "$T0" | go hash-object -t commit -w --literally --stdin)"
MERGE="$(go commit-tree -p "$ROOT" -p "$SIGNED" -m "merge" "$ROOT^{tree}")"
go update-ref refs/heads/main "$MERGE"
unset GIT_AUTHOR_DATE GIT_COMMITTER_DATE
OUT="$(bash "$S" --repo "$R_ODD" --branch main --since 2026-01-05 --until 2026-01-06)" || fail "unusual merged commits exited non-zero"
expect "empty, signed, undated and control-byte commits are measured" \
  '[.totals.deployments, .totals.change_lead_time_hours_median]' '[2,0]'

if OUT="$(TMPDIR="$TMP/missing" run 2>&1)"; then
  fail "a failed mktemp exited 0"
elif [[ "$OUT" == *"delivery-metrics: could not create temporary directory"* ]]; then
  pass "a failed mktemp is named"
else
  fail "a failed mktemp printed: $OUT"
fi

R_DEC="$TMP/repo-decline"
mkdir -p "$R_DEC"
git init -q -b main "$R_DEC"
gd() { git_in "$R_DEC" "$@"; }
T_DEC=1775433600
for w in 1 2; do
  for i in 0 1 2 3; do
    ts=$((T_DEC + ((w - 1) * 168 + i) * H))
    printf 'w%s-%s\n' "$w" "$i" >"$R_DEC/w$w-$i.txt"
    gd add -- "w$w-$i.txt"
    GIT_AUTHOR_DATE="$ts +0000" GIT_COMMITTER_DATE="$((ts + 2 * H)) +0000" gd commit -q -m "feat: w$w-$i"
  done
done
OUT="$(bash "$S" --repo "$R_DEC" --branch main --since 2026-04-06 --until 2026-05-03)" || fail "decline window exited non-zero"
expect "decline window: 4-week counts are [4,4,0,0]" '[.trend[].deployments]' '[4,4,0,0]'
OUT="$(bash "$S" --repo "$R_DEC" --branch main --since 2026-04-06 --until 2026-05-03 --json --unattended)" || fail "decline handoff exited non-zero"
expect "decline handoff: emits deployment-frequency candidate for [4,4,0,0]" \
  '[.candidates[] | select(.id == "delivery-throughput:deployment-frequency") | [.rung, .human_gated, .metrics.early_deployments_per_period, .metrics.recent_deployments_per_period]]' \
  '[[2,true,4,0]]'

R_STEADY="$TMP/repo-steady"
mkdir -p "$R_STEADY"
git init -q -b main "$R_STEADY"
gs() { git_in "$R_STEADY" "$@"; }
T_STEADY=1788220800
for ((d = 0; d < 93; d++)); do
  ts=$((T_STEADY + d * 86400 + 3600))
  GIT_AUTHOR_DATE="$((ts - 3600)) +0000" GIT_COMMITTER_DATE="$ts +0000" gs commit -q --allow-empty -m "feat: day-$d"
done
OUT="$(bash "$S" --repo "$R_STEADY" --branch main --bucket month --since 2026-09-01 --until 2026-12-02)" || fail "steady mid-month window exited non-zero"
expect "steady mid-month: monthly counts reflect 2-day final month" '[.trend[].deployments]' '[30,31,30,2]'
OUT="$(bash "$S" --repo "$R_STEADY" --branch main --bucket month --since 2026-09-01 --until 2026-12-02 --json --unattended)" || fail "steady mid-month handoff exited non-zero"
expect "steady mid-month handoff: no false deployment-frequency candidate" \
  '[.candidates[] | select(.id == "delivery-throughput:deployment-frequency")] | length' \
  '0'

_s_dir="$(cd "$(dirname "$S")" && pwd)"
SCHEMA="${_s_dir%/*/*/*}/schemas/work-items.schema.json"
SCHEMA_DEFAULT="$(jq -r '.properties.delivery_deploy_signal.default // empty' "$SCHEMA" 2>/dev/null)"
if [[ "$SCHEMA_DEFAULT" == merge-to-default-branch ]]; then
  pass "schema: delivery_deploy_signal default"
else
  fail "schema: delivery_deploy_signal default is '$SCHEMA_DEFAULT', expected merge-to-default-branch"
fi
OUT="$WINDOW_OUT"
expect "schema default is the script's default" '.deploy_signal' "\"$SCHEMA_DEFAULT\""
SIGNALS=0
while IFS= read -r signal; do
  SIGNALS=$((SIGNALS + 1))
  if OUT="$(run --deploy-signal "$signal" </dev/null)" &&
    [[ "$(jq -r '.deploy_signal' <<<"$OUT")" == "$signal" ]]; then
    pass "schema value accepted by the script: $signal"
  else
    fail "schema value not accepted by the script: $signal"
  fi
done < <(jq -r '.properties.delivery_deploy_signal.enum[]?' "$SCHEMA" 2>/dev/null)
((SIGNALS > 0)) || fail "schema: delivery_deploy_signal lists no value"

usage_error() {
  local name="$1"
  shift
  bash "$S" "$@" >/dev/null 2>&1
  local rc=$?
  if [[ "$rc" == 2 ]]; then pass "usage error: $name"; else fail "usage error: $name exited $rc, expected 2"; fi
}
usage_error "unknown deploy signal" --repo "$R" --branch main --deploy-signal release-tag
usage_error "unknown bucket" --repo "$R" --branch main --bucket day
usage_error "malformed date" --repo "$R" --branch main --since 2026/01/05
usage_error "impossible date" --repo "$R" --branch main --since 2026-02-31 --until 2026-04-01
usage_error "since after until" --repo "$R" --branch main --since 2026-02-01 --until 2026-01-01
usage_error "unknown branch" --repo "$R" --branch nope
usage_error "no origin/HEAD and no --branch" --repo "$R"
usage_error "argument given twice" --repo "$R" --repo "$R"
usage_error "--json given twice" --repo "$R" --branch main --json --json
usage_error "--json and --handoff-json combined" --repo "$R" --branch main --json --handoff-json
usage_error "--unattended given twice" --repo "$R" --branch main --unattended --unattended
usage_error "unknown argument" --repo "$R" --verbose

((FAILED == 0)) || {
  echo "$FAILED failed" >&2
  exit 1
}
echo "all passed"
