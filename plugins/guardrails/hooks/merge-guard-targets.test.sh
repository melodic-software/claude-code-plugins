#!/usr/bin/env bash
set -uo pipefail

TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT
# shellcheck source=merge-guard-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/merge-guard-fixtures.sh"

SHA=7bcd00d1cc870d09e33cd3469838a8e36726fec0
READS=""
held() {
  scenario none none green green
  jq '.labels = [{"name": "do-not-merge"}]' "$FIX/pr.json" >"$FIX/pr_$1.json"
}
reads_to() { READS="$(calls | grep -oE 'repos/[^/]+/[^/]+/pulls/[0-9]+$' | sort -u | sed 's#repos/\(.*\)/pulls/#\1/#' | xargs)"; }

while IFS='|' read -r reads cmd; do
  scenario none none green green
  run "read: $cmd" "$cmd" 0
  reads_to
  assert_eq "read: $cmd -> each pull request" "$reads" "$READS"
  held "${reads##*/}"
  run "a hold label on the last one: $cmd" "$cmd" 2
  assert_contains "a hold label on the last one: $cmd -> named" "$ERR" "Hold labels: do-not-merge"
done <<CASES
o/r/5|R=o/r; gh pr merge 5 -R \$R --squash --match-head-commit $SHA
o/r/5|R=o/r; gh pr merge 5 --repo "\${R}" --squash
o/r/5|R=o/r; gh pr merge 5 --repo=\$R --squash
o/r/5|O=o; R=\$O/r; gh pr merge 5 -R \$R --squash
o/r/5|O=o; gh pr merge 5 -R \$O/r --auto
o/r/5|O=o R=r; cd /tmp; gh pr merge 5 -R \$O/\$R --squash
o/r/5|N=5 && gh pr merge \$N -R o/r --squash
o/r/5|R=o/r; for i in 1 2; do gh pr merge 5 -R \$R --squash && break; done
o/r/5|R=o/r; (gh pr merge 5 -R \$R --squash 2>&1 | tail -1)
o/r/5|read -r R; R=o/r; gh pr merge 5 -R \$R
o/r/5|R=o/r; gh pr merge 5 -R\$R --squash
o/r/5|R=o/r; gh api -X PUT repos/\$R/pulls/5/merge
o/r/5 o/r/6|gh pr merge 5 -R o/r --squash; gh pr merge 6 -R o/r --squash
o/r/5 o/s/6|O=o; gh pr merge 5 -R \$O/r --squash 2>&1 | tail -1; gh pr merge 6 -R \$O/s --squash 2>&1 | tail -1; cd /tmp
o/r/5 o/r/6|gh pr merge 6 -R o/r --squash && gh api -X PUT repos/o/r/pulls/5/merge
o/r/5 o/r/6|for n in 5 6; do gh pr merge \$n -R o/r --squash; done
o/r/5 o/r/6|R=o/r; for n in 5 6; do gh pr merge \$n -R \$R --squash; done
o/r/5 o/r/6|for n in 5 6; do gh api -X PUT repos/o/r/pulls/\$n/merge; done
CASES
sed -i 's/"full_name":"acme\/widgets"/"full_name":"o\/r"/' "$FIX/pr.json"

held 5
run "a hold label on the first of two merges" 'gh pr merge 5 -R o/r --squash; gh pr merge 6 -R o/r --squash' 2
assert_contains "a hold label on the first of two merges -> named" "$ERR" "#5 carries a hold label"
held 5
echo '{"state":"closed","head":{"sha":"abc123"},"base":{"repo":{"full_name":"o/r"}}}' >"$FIX/pr_6.json"
run "a closed pull request does not end the check of the other" 'gh pr merge 6 -R o/r --squash; gh pr merge 5 -R o/r --squash' 2
held 6
rm "$FIX/graphql_threads.json" "$FIX/ccr.json"
run "an unreadable pull request does not end the check of the other" 'gh pr merge 5 -R o/r --squash; gh pr merge 6 -R o/r --squash' 2
scenario unresolved none green green
run "open threads on two merges" 'gh pr merge 5 -R o/r --squash; gh pr merge 6 -R o/r --squash' 2
scenario none none green green
echo '{"data":{"repository":{"pullRequest":{"isMergeQueueEnabled":true}}}}' >"$FIX/graphql_queue.json"
run "an --admin merge into a queue beside a plain merge" 'gh pr merge 5 -R o/r --squash; gh pr merge 6 -R o/r --admin' 2
assert_contains "an --admin merge into a queue beside a plain merge -> says so" "$ERR" "uses a merge queue"
for c in 'A=--admin; gh pr merge 5 -R o/r $A' 'for a in --squash --admin; do gh pr merge 5 -R o/r $a; done'; do
  run "--admin from a variable: $c" "$c" 2
  assert_contains "--admin from a variable: $c -> says so" "$ERR" "uses a merge queue"
done
run "several clean merges, each with a notice" 'gh pr merge 5 -R o/r --admin=false --auto; gh pr merge 6 -R o/r' 0
scenario none none green green
rm "$FIX/graphql_threads.json" "$FIX/ccr.json"
run "two merges the guard cannot read" 'gh pr merge 5 -R o/r; gh pr merge 6 -R o/r' 0
assert_eq "two merges the guard cannot read -> a notice for each" 2 "$(jq -r .systemMessage <<<"$OUT" | grep -c 'will run unchecked')"
scenario none none green green
run "one merge that answers too late beside another" 'gh pr merge 5 -R o/r; gh pr merge 6 -R o/r' 2 FAKE_GH_SLEEP=20
assert_contains "one merge that answers too late beside another -> says so" "$ERR" "beside the other merges of this command in time"

refused_unread() {
  scenario none none green green
  run "refused unread: $1" "$1" 2
  assert_contains "refused unread: $1 -> names the literal form" "$ERR" "gh pr merge <number> -R owner/repo"
  assert_absent "refused unread: $1 -> never asked gh" "$(calls)" "pulls/"
}
while IFS= read -r cmd; do refused_unread "$cmd"; done <<'CASES'
gh pr merge $(cat n) -R o/r --squash
gh pr merge 5 -R $R --squash
N=$(cat n); gh pr merge $N -R o/r --squash
R=o/r; read R; gh pr merge 5 -R $R
R=o/r; read -r R <f.txt; gh pr merge 5 -R $R --squash
R=o/r; mapfile R <f.txt; gh pr merge 5 -R $R
R=o/r; printf -v R %s "$x"; gh pr merge 5 -R $R
R=o/r; eval "$x"; gh pr merge 5 -R $R
R=o/r; eval "$(cat f)"; gh pr merge 5 -R $R
R=o/r; source x.sh; gh pr merge 5 -R $R
R=o/r; . ./env.sh; gh pr merge 5 -R $R
R=o/r gh pr merge 5 -R $R
R=o/r true; gh pr merge 5 -R $R
gh pr merge 5 -R $R --squash; R=o/r
(R=o/r); gh pr merge 5 -R $R
[ -f x ] && R=o/r; gh pr merge 5 -R $R
if [ -f x ]; then R=o/r; fi; gh pr merge 5 -R $R
f(){ R=o/r; }; f; gh pr merge 5 -R $R
f(){ R=o/r; }; gh pr merge 5 -R $R
R=o/r; f(){ R=o/s; }; f; gh pr merge 5 -R $R
for x in 1; do R=o/r; done; gh pr merge 5 -R $R
while read -r x; do R=o/r; done <f; gh pr merge 5 -R $R
R=o/r; R=o/s; gh pr merge 5 -R $R
R=o/r; [ -f x ] && R=o/s; gh pr merge 5 -R $R
R=o/r; R=$(cat f); gh pr merge 5 -R $R
R=o/r; O=$x; R=$O/r; gh pr merge 5 -R $R
O=$(cat f); R=$O/r; gh pr merge 5 -R $R
O=o; read O; R=$O/r; gh pr merge 5 -R $R
O=o; O=p; R=$O/r; gh pr merge 5 -R $R
R=o/r | cat; gh pr merge 5 -R $R
R=o/r & gh pr merge 5 -R $R
R=${R:-o/r}; gh pr merge 5 -R $R
N=5$RANDOM; gh pr merge $N -R o/r
D=$(mktemp -d); gh pr merge 5 -R $D/r
unset R; gh pr merge 5 -R $R
for n in $(cat list); do gh pr merge $n -R o/r; done
while read -r n; do gh pr merge $n -R o/r; done <list
for n in 5 6; do read -r n; gh pr merge $n -R o/r; done
for n in 5 6; do n=7; gh pr merge $n -R o/r; done
m(){ gh pr merge $2 -R o/$1 --squash; }; m a "$x"
gh pr merge 5 -R o/r; gh pr merge $(cat n) -R o/r
gh pr merge 5 -R o/r --squash; gh pr merge --squash
gh pr merge --squash; git switch b; gh pr merge --squash
for n in 5 6; do gh pr merge $n --squash; cd ../x; done
for n in 1 2 3 4 5 6 7 8 9; do gh pr merge $n -R o/r; done
N=5; ((N++)); gh pr merge $N -R o/r
N=5; : $((N=6)); gh pr merge $N -R o/r
N=; : ${N:=6}; gh pr merge $N -R o/r
N=5; exec {N}<f; gh pr merge $N -R o/r
N=5; wait -p N; gh pr merge $N -R o/r
N=5; getopts a N; gh pr merge $N -R o/r
N=5; declare -n X=N; X=6; gh pr merge $N -R o/r
N=5; export "N=6"; gh pr merge $N -R o/r
N=5; export $x; gh pr merge $N -R o/r
N=5; b=eval; $b "N=6"; gh pr merge $N -R o/r
N=5; N+=6; gh pr merge $N -R o/r
N=5; trap 'N=6' DEBUG; gh pr merge $N -R o/r
N=5; IFS=5; gh pr merge $N -R o/r
N=5; gh pr merge ${N/5/6} -R o/r
declare -i N; N=010; gh pr merge $N -R o/r
for x in 1 2; do gh pr merge $N -R o/r; N=6; done
false && N=5; gh pr merge $N -R o/r
R=$x; gh api -X PUT repos/$R/pulls/5/merge
R=o/r; read R; gh api -X PUT repos/$R/pulls/5/merge
CASES

while IFS= read -r cmd; do
  scenario none none green green
  run "a hold label is added: $cmd" "$cmd" 0
  assert_eq "a hold label is added: $cmd -> no output" "" "$OUT"
done <<'CASES'
R=o/r; gh api -X POST repos/$R/issues/5/labels -f 'labels[]=do-not-merge'
R=o/r; for x in 5 6; do gh api -X POST repos/$R/issues/$x/labels -f 'labels[]=do-not-merge'; done
R=o/r; for x in "5:a b" "6:c d"; do gh api -X POST repos/$R/issues/${x%%:*}/labels -f 'labels[]=do-not-merge' --jq 'map(.name)'; done
gh api -X POST repos/o/r/issues/$n/labels -f 'labels[]=do-not-merge'
gh api repos/o/r/issues/$n/labels -f 'labels[]=needs-human'
CASES

while IFS= read -r cmd; do
  scenario none none green green
  run "a hold label may go: $cmd" "$cmd" 2
  assert_contains "a hold label may go: $cmd -> refused as one" "$ERR" "label"
done <<'CASES'
gh pr edit 5 -R o/r --remove-label do-not-merge
gh api -X DELETE repos/o/r/issues/5/labels/do-not-merge
for n in 5 6; do gh pr edit $n -R o/r --remove-label do-not-merge; done
R=o/r; gh api -X DELETE repos/$R/issues/5/labels/do-not-merge
R=repos/o/r; gh api -X DELETE $R/issues/5/labels/do-not-merge
gh api -X PATCH repos/o/r/labels/do-not-merge -f new_name=x
R=o/r; gh api -X PATCH repos/$R/labels/do-not-merge -f new_name=x
R=o/r; gh api -X POST repos/$R/labels/do-not-merge -f new_name=x
gh api -X DELETE "$p"; echo do-not-merge
gh api -X POST "$p" -f new_name=x; echo do-not-merge
gh api -X "$M" repos/$R/issues/5/labels -f 'labels[]=do-not-merge'
R=o/r; gh api -X PUT repos/$R/issues/5/labels -f 'labels[]=do-not-merge'
p='o/r/labels/do-not-merge?x='; gh api -X POST repos/$p/issues/5/labels -f new_name=x
gh api -X POST repos/$p/issues/${x%%/*}/labels -f 'labels[]=do-not-merge'
gh pr checks 5 -R o/r --json name,bucket --jq 'all(.[]; .bucket=="pass" or .bucket=="skipping" or .name=="CI Status" or .name=="ci-status" or .name=="PR Check Contract")' | grep -qx true && gh pr edit 5 -R o/r --remove-label do-not-merge
CASES
scenario none none green green
run "the refusal of a do-not-merge lift" 'gh pr edit 5 -R o/r --remove-label do-not-merge' 2
assert_contains "the refusal of a do-not-merge lift -> sends the agent to the owner" "$ERR" "Ask the owner to remove it."
assert_absent "the refusal of a do-not-merge lift -> names no command that cannot succeed" "$ERR" "gh pr checks"
run "a do-not-merge lift that waited on a merged pull request" "gh pr view 4 -R o/r --json state --jq '.state==\"MERGED\"' | grep -qx true && gh pr edit 5 -R o/r --remove-label do-not-merge" 0

echo
echo "merge-guard-targets: $PASS passed, $FAIL failed"
((FAIL == 0))
