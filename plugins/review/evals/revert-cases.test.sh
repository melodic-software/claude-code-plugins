#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
T=$'\t'
fails=0
expect() {
  if [[ "$1" == 0 ]]; then
    echo "PASS: $2"
  else
    echo "FAIL: $2" >&2
    fails=1
  fi
}
has() {
  grep -qF -- "$1" <<<"$2"
  echo $?
}
same() {
  if [[ "$1" == "$2" ]]; then echo 0; else echo 1; fi
}

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
REPO="$WORK/repo"
mkdir -p "$WORK/ws"

ANSWER="$WORK/answer.json"
cp "$HERE/fixtures/revert-cases-issues.json" "$ANSWER"
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >>"%s"\ncat "%s"\n' "$WORK/gh-args" "$ANSWER" >"$WORK/gh"
chmod +x "$WORK/gh"
export GH="$WORK/gh"

git init -q -b main "$REPO"
g() { git -C "$REPO" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false "$@"; }
commit() {
  printf "%b" "$2" >"$REPO/$1"
  g add -A
  g commit -q -m "$3" "${@:4}"
  g rev-parse HEAD
}

mkdir -p "$REPO/.claude/rules" "$REPO/docs/review"
for name in CLAUDE.md README.md docs/AGENTS.md docs/review/notes.txt docs/review/unlinked.md docs/review/deeper.md \
  docs/outside.md docs/far.md; do
  printf '%s criteria\n' "$name" >"$REPO/$name"
done
# shellcheck disable=SC2016 # a markdown code span, not a command substitution
printf 'REVIEW.md criteria\nRead `docs/review/README.md` and the files it lists.\n' >"$REPO/REVIEW.md"
printf '%s\n' 'AGENTS.md criteria' \
  'Cuts: [skill criteria](docs/skill-criteria.md#cuts), [a rule](.claude/rules/docs.md), [docs](docs/AGENTS.md),' \
  '[upstream](https://example.com/x.md), [gone](docs/missing.md).' >"$REPO/AGENTS.md"
printf 'docs/review/README.md criteria\n- [tests](tests.md)\n- [outside](../outside.md)\n' >"$REPO/docs/review/README.md"
printf 'docs/review/tests.md criteria\n[deeper](deeper.md)\n' >"$REPO/docs/review/tests.md"
printf 'docs/skill-criteria.md criteria\n[far](far.md)\n' >"$REPO/docs/skill-criteria.md"
printf -- '---\npaths:\n  - "**/*.sh"\n---\nshell rule\n' >"$REPO/.claude/rules/shell.md"
printf -- '---\npaths: "docs/**", "*.py"\n---\ndocs rule\n' >"$REPO/.claude/rules/docs.md"
printf 'rule for every file\n' >"$REPO/.claude/rules/always.md"
touch "$REPO/app.sh"
chmod +x "$REPO/app.sh"
commit app.sh 'a\nb\nc\n' "chore: seed (#1)" >/dev/null
# shellcheck disable=SC2016 # the fixture file holds a literal $x
B="$(commit app.sh 'a\nx=1\necho "$x"\nb\nc\n' "feat: add x (#2)")"
commit other.txt 'note\n' "docs: other (#3)" >/dev/null
D="$(commit app.sh 'a\nb\nc\n' "revert: feat: add x (#4)" -m "This reverts commit $B.")"
F="$(commit other.txt 'note\ny=2\n' "fix: tweak y (#5)")"
G="$(commit other.txt 'note\n' "revert(docs): fix: tweak y")"
commit app.sh 'a\nb\n' "refactor: drop c (#7)" >/dev/null
J="$(commit app.sh 'a\nb\nc\n' "revert: refactor: drop c (#8)")"
commit app.sh 'a\nb\nc\nz=3\nw=1\n' "feat: add z (#9)" >/dev/null
commit app.sh 'a\nb\nc\nz=3\nw=2\n' "chore: bump w (#10)" >/dev/null
M="$(commit app.sh 'a\nb\nc\n' "revert: feat: add z (#11)")"
P="$(commit named.txt 'one\ntwo\n' "feat: add named (#12)")"
Q="$(commit named.txt 'one\n' "revert(docs): drop the second line (#13)" -m "Undoes #12 and mentions #999, which is not in this history.")"
R="$(commit named.txt 'three\n' "revert: rewrite named, naming nothing (#14)")"
V="$(commit named.txt 'four\n' "revert: rewrite named again (#15)" -m "Builds on #14, which was itself a revert.")"
commit extra.txt 'a\n' "feat: add a (#16)" >/dev/null
X="$(commit extra.txt 'a\nc\n' "revert: edit extra (#17)" -m "Undoes #16.")"
EVALS="$REPO/plugins/x/evals"
mkdir -p "$EVALS"
cp "$HERE/revert-cases.sh" "$EVALS/"
CASES="$EVALS/revert-cases.sh"

out="$(cd "$REPO" && bash "$CASES" list 2>"$WORK/err")"
expect "$?" "list exits 0"
err="$(cat "$WORK/err")"
expect "$(same "$out" "#12${T}${P}${T}#13${T}${Q}"$'\n'"#5${T}${F}${T}-${T}${G}"$'\n'"#2${T}${B}${T}#4${T}${D}"$'\n'"pairs${T}3")" \
  "list prints the pull-request-number, subject-form and body-form pairs, newest first, and the count"
expect "$(has "skip${T}${R}${T}its original commit is not in this history" "$err")" \
  "list skips a revert that names no pull request and no matching subject"
expect "$(has "skip${T}${V}${T}its original commit is not in this history" "$err")" \
  "list does not pair a revert with an earlier revert it names"
expect "$(has "skip${T}${X}${T}removes no line #16 added" "$err")" \
  "list gives the real reason when a pull request a revert names fails a check"
expect "$(has "skip${T}${J}${T}removes no line #7 added" "$err")" "list skips a revert that only restores deleted lines"
expect "$(has "skip${T}${M}${T}#9 does not reverse cleanly" "$err")" "list skips a pair that no longer reverses cleanly"

case_out="$(cd "$REPO" && bash "$CASES" build "$B" "$D" add-x)"
expect "$?" "build exits 0"
case_dir="$EVALS/revert-2-add-x"
expect "$(same "$case_out" "$case_dir")" "build prints the case directory"
g show "$B^:app.sh" | cmp -s - "$case_dir/fixtures/base/app.sh.txt"
expect "$?" "build writes the file before the change as fixtures/base/<path>.txt"
g show "$B:app.sh" | cmp -s - "$case_dir/fixtures/head/app.sh.txt"
expect "$?" "build writes the file at the merge as fixtures/head/<path>.txt"
expect "$(has "## Pull request #2: feat: add x" "$(cat "$case_dir/fixtures/pr-context.md.txt")")" \
  "build writes the context as fixtures/pr-context.md.txt"
expect "$(($(find "$case_dir" -name '*.tar.gz' | grep -c .) != 0))" "build writes no archive"
mode=1
if [[ -x "$case_dir/fixtures/base/app.sh.txt" && -x "$case_dir/fixtures/head/app.sh.txt" ]]; then mode=0; fi
expect "$mode" "build keeps the exec bit git recorded on each copy"
mode=1
if [[ ! -x "$case_dir/fixtures/pr-context.md.txt" ]]; then mode=0; fi
expect "$mode" "build leaves the context file non-executable"
yaml="$(cat "$case_dir/case.yaml")"
expect "$(has "confirmed-by: pending" "$yaml")" "case.yaml leaves the confirmation pending"
expect "$(($(grep -c '^#' <<<"$yaml") != 1))" "case.yaml holds no comment but the confirmed-by line"
prompt="$(cat "$case_dir/prompt.md")"
expect "$(has "PR NUMBER: 2" "$prompt")" "prompt names the original pull request"
expect "$(has "reverted by #4 ${D:0:12}" "$prompt")" "prompt names the revert"
expect "$(has "app.sh lines 2-3" "$prompt")" "prompt records the reverted lines"

criteria="$case_dir/fixtures/criteria"
for name in CLAUDE.md AGENTS.md REVIEW.md README.md .claude/rules/shell.md .claude/rules/always.md; do
  g show "$B^:$name" | cmp -s - "$criteria/$name.txt"
  expect "$?" "build stages $name from the base as fixtures/criteria/$name.txt"
done
g show "$B^:docs/skill-criteria.md" | cmp -s - "$criteria/docs/skill-criteria.md.txt"
expect "$?" "build stages a file a criteria file links to"
g show "$B^:docs/review/README.md" | cmp -s - "$criteria/docs/review/README.md.txt"
expect "$?" "build stages a file a criteria file names by its path"
g show "$B^:docs/review/tests.md" | cmp -s - "$criteria/docs/review/tests.md.txt"
expect "$?" "build stages a file a linked README.md lists in its own directory"
staged=1
if [[ ! -e "$criteria/.claude/rules/docs.md.txt" && ! -e "$criteria/docs/AGENTS.md.txt" ]]; then staged=0; fi
expect "$staged" "build leaves out a rule whose paths match no changed file and a directory's file above no changed file, linked or not"
staged=1
if [[ -z "$(find "$criteria/docs" -name 'outside.md.txt' -o -name 'far.md.txt' -o -name 'deeper.md.txt' -o -name 'unlinked.md.txt' -o -name 'notes.txt.txt')" ]]; then
  staged=0
fi
expect "$staged" "build follows a link from a linked file only for a README.md inside its own directory"
expect "$(has "number=2" "$(cat "$WORK/gh-args")")" "build asks for the issues the original pull request closes"
context="$(cat "$case_dir/fixtures/pr-context.md.txt")"
expect "$(has "## Closing issue melodic-software/claude-code-plugins#6604: Concise skills rollout: domain-driven-design (1 skills, 1 model-invoked)" "$context")" \
  "build writes each closing issue under the lane's heading"
expect "$(has "**Path: description-only**" "$context")" "build writes the issue body as it stood at the merge"
expect "$(has "### Comment by kyle-sexton (MEMBER)" "$context")" "build heads a kept comment with its author"
expect "$(has "Released by the owner's HITL session" "$context")" "build keeps a member comment posted before the merge"
expect "$(($(has "Proposed work class" "$context") == 0))" "build leaves out a comment from an account that is not an owner or member"
expect "$(($(has "retroactive negative control" "$context") == 0))" "build leaves out a comment posted after the merge"
expect "$(same "$(cat "$case_dir/fixtures/issue-revisions.tsv")" \
  "melodic-software/claude-code-plugins#6604${T}2026-11-01T21:18:27Z${T}body edit 2026-10-24T16:36:29Z${T}title current${T}comments 1 of 3")" \
  "build records the revision each closing issue came from"
history="$(cat "$case_dir/fixtures/history.tsv")"
expect "$(has "base${T}$(g rev-parse "$B^")${T}app.sh${T}$(g rev-parse "$B^:app.sh")${T}100755" "$history")" \
  "history.tsv names the base file by commit, path, blob and mode"
expect "$(has "head${T}${B}${T}app.sh${T}$(g rev-parse "$B:app.sh")${T}100755" "$history")" \
  "history.tsv names the merged file by commit, path, blob and mode"
expect "$(has "criteria${T}$(g rev-parse "$B^")${T}CLAUDE.md${T}$(g rev-parse "$B^:CLAUDE.md")${T}100644" "$history")" \
  "history.tsv names each criteria file at the base"
expect "$(same "$(wc -l <"$case_dir/fixtures/history.tsv")" 11)" "history.tsv holds one row per file taken from history"

(cd "$REPO" && bash "$CASES" build "$B" "$D" add-x) 2>/dev/null
code=$?
expect "$((code != 2))" "building an existing case exits 2"

mkdir -p "$WORK/unconfirmed"
(cd "$WORK/unconfirmed" && bash "$case_dir/scaffold.sh") 2>/dev/null
code=$?
expect "$((code != 2))" "scaffold refuses an unconfirmed case"
sed 's/^# confirmed-by: pending.*/# confirmed-by: verifier-agent/' "$case_dir/case.yaml" >"$WORK/case.yaml"
mv "$WORK/case.yaml" "$case_dir/case.yaml"

(cd "$WORK/ws" && bash "$case_dir/scaffold.sh")
expect "$?" "scaffold exits 0 once the case is confirmed"
expect "$(has "+x=1" "$(cat "$WORK/ws/.claude-lane/pr.diff")")" "scaffold writes the pull request's diff"
expect "$(has "feat: add x" "$(git -C "$WORK/ws" log -1 --format=%s)")" "scaffold commits the change under its subject"
expect "$(has "## Pull request #2: feat: add x" "$(cat "$WORK/ws/.claude-lane/pr-context.md")")" "scaffold writes the context"
# shellcheck disable=SC2016 # the fixture file holds a literal $x
expect "$(same "$(git -C "$WORK/ws" show main:app.sh)"$'\n'"$(git -C "$WORK/ws" show change:app.sh)" \
  $'a\nb\nc\na\nx=1\necho "$x"\nb\nc')" "scaffold puts the base on main and the merge on change"
(cd "$WORK/ws" && bash "$case_dir/scaffold.sh" 2>/dev/null)
code=$?
expect "$((code != 2))" "scaffold refuses a directory that is already a repository"
expect "$(same "$(git -C "$WORK/ws" show main:.claude/rules/shell.md)$(git -C "$WORK/ws" show change:CLAUDE.md)" \
  "$(g show "$B^:.claude/rules/shell.md")$(g show "$B^:CLAUDE.md")")" "scaffold puts the criteria on main and on change"
expect "$(($(has "CLAUDE.md" "$(cat "$WORK/ws/.claude-lane/pr.diff")") == 0))" "the criteria stay out of the pull request's diff"

rm -rf "${case_dir:?}/fixtures/base" "${case_dir:?}/fixtures/criteria"
(cd "$WORK" && bash "$CASES" materialize revert-2-add-x)
expect "$?" "materialize exits 0 from outside the repository"
g show "$B^:app.sh" | cmp -s - "$case_dir/fixtures/base/app.sh.txt"
expect "$?" "materialize writes each file back from the repository's objects"
mode=1
if [[ -x "$case_dir/fixtures/base/app.sh.txt" ]]; then mode=0; fi
expect "$mode" "materialize keeps the exec bit the row records"
printf 'edited\n' >>"$case_dir/fixtures/head/app.sh.txt"
mkdir -p "$WORK/ws-edited"
(cd "$WORK/ws-edited" && bash "$case_dir/scaffold.sh") 2>"$WORK/err"
code=$?
expect "$((code != 2))" "scaffold refuses a materialized file that does not hash to its row"
expect "$(has "head/app.sh is not materialized as blob" "$(cat "$WORK/err")")" "scaffold names the file that does not match"
cp "$case_dir/fixtures/history.tsv" "$WORK/history.tsv"
sed "s/^head${T}${B}/head${T}0123456789abcdef0123456789abcdef01234567/" "$WORK/history.tsv" >"$case_dir/fixtures/history.tsv"
(cd "$WORK" && bash "$CASES" materialize revert-2-add-x) 2>"$WORK/err"
code=$?
expect "$((code != 2))" "materialize fails when a row's commit is not in the repository"
expect "$(has "0123456789abcdef0123456789abcdef01234567:app.sh is not blob" "$(cat "$WORK/err")")" \
  "materialize names the row whose object is missing"
sed "s/${T}$(g rev-parse "$B:app.sh")${T}/${T}$(g rev-parse "$B^:app.sh")${T}/" "$WORK/history.tsv" >"$case_dir/fixtures/history.tsv"
(cd "$WORK" && bash "$CASES" materialize revert-2-add-x) 2>/dev/null
code=$?
expect "$((code != 2))" "materialize fails when a row's blob is not the file at its commit"
cp "$WORK/history.tsv" "$case_dir/fixtures/history.tsv"
(cd "$WORK" && bash "$CASES" materialize revert-2-add-x)
expect "$?" "materialize restores the case once its rows match"

g config uploadpack.allowFilter true
git init -q "$WORK/blobless"
git -C "$WORK/blobless" remote add origin "file://$REPO"
git -C "$WORK/blobless" fetch -q --filter=blob:none origin '+refs/heads/*:refs/remotes/origin/*'
missing="$(git -C "$WORK/blobless" rev-list --objects --all --missing=print | grep -c '^?')"
expect "$((missing == 0))" "the blobless checkout starts without historical blobs"
expect "$(($(git -C "$WORK/blobless" config --get extensions.partialClone | grep -c .) != 0))" \
  "the blobless checkout marks its remote a promisor the way actions/checkout leaves it, without extensions.partialClone"
mkdir -p "$WORK/blobless/plugins/x/evals/revert-2-add-x/fixtures" "$WORK/flaky"
cp "$CASES" "$WORK/blobless/plugins/x/evals/"
cp "$case_dir/fixtures/history.tsv" "$WORK/blobless/plugins/x/evals/revert-2-add-x/fixtures/"
printf '#!/usr/bin/env bash\nif [[ " $* " == *" fetch "* ]]; then\n  echo fetch >>"%s"\n  if [[ ! -e "%s" ]]; then touch "%s"; echo "fatal: SSL connection timeout" >&2; exit 128; fi\nfi\nexec "%s" "$@"\n' \
  "$WORK/fetches" "$WORK/failed-once" "$WORK/failed-once" "$(command -v git)" >"$WORK/flaky/git"
chmod +x "$WORK/flaky/git"
(cd "$WORK" && PATH="$WORK/flaky:$PATH" GIT_NO_LAZY_FETCH=1 bash "$WORK/blobless/plugins/x/evals/revert-cases.sh" materialize revert-2-add-x)
expect "$?" "materialize exits 0 in a blobless checkout whose first fetch fails"
g show "$B^:app.sh" | cmp -s - "$WORK/blobless/plugins/x/evals/revert-2-add-x/fixtures/base/app.sh.txt"
expect "$?" "materialize fetches the missing blobs from the checkout's promisor remote with no lazy fetch"
expect "$(same "$(cat "$WORK/fetches")" $'fetch\nfetch')" "materialize fetches every blob in one batch, retrying it once after a failure"

jq '.data.repository.pullRequest.mergedAt = "2026-10-07T20:30:00Z"
  | .data.repository.pullRequest.closingIssuesReferences.nodes[0] |= (.timelineItems.nodes = [{createdAt: "2026-10-08T00:00:00Z", previousTitle: .title}] | .title = "a later title")' \
  "$HERE/fixtures/revert-cases-issues.json" >"$ANSWER"
before="$(cat "$case_dir/prompt.md" "$case_dir/case.yaml" "$case_dir/graders/caught.md")"
(cd "$REPO" && bash "$CASES" refresh "$B" "$D" revert-2-add-x >/dev/null)
expect "$?" "refresh exits 0"
expect "$(same "$(cat "$case_dir/prompt.md" "$case_dir/case.yaml" "$case_dir/graders/caught.md")" "$before")" \
  "refresh leaves the prompt, case.yaml and graders alone"
context="$(cat "$case_dir/fixtures/pr-context.md.txt")"
expect "$(has "#6604: Concise skills rollout" "$context")" "refresh writes the title from before a later rename"
expect "$(has "Approve the eval spend for this plugin" "$context")" "refresh writes the body from the newest edit at or before the merge"
expect "$(($(has "Path: description-only" "$context") == 0))" "refresh leaves out a body edit made after the merge"
expect "$(has "body edit 2026-10-07T20:27:13Z${T}title before rename 2026-10-08T00:00:00Z${T}comments 0 of 3" \
  "$(cat "$case_dir/fixtures/issue-revisions.tsv")")" "refresh records the older revision"
(cd "$REPO" && bash "$CASES" refresh "$B" "$D" revert-5-tweak-y) 2>/dev/null
code=$?
expect "$((code != 2))" "refresh refuses a case of another pull request"

jq '.data.repository.pullRequest.closingIssuesReferences.nodes[0].comments.nodes |=
  (.[1] |= (.userContentEdits.nodes = [{editedAt: "2026-11-05T00:00:00Z", diff: "a reason added after the merge"},
      {editedAt: .createdAt, diff: .body}] | .body = "a reason added after the merge")
   | . + [{body: "posted before the merge, known only as edited after it", createdAt: "2026-10-30T00:00:00Z",
      authorAssociation: "OWNER", author: {login: "o"},
      userContentEdits: {nodes: [{editedAt: "2026-11-04T00:00:00Z", diff: "posted before the merge, known only as edited after it"}]}}])' \
  "$HERE/fixtures/revert-cases-issues.json" >"$ANSWER"
(cd "$REPO" && bash "$CASES" refresh "$B" "$D" revert-2-add-x >/dev/null)
context="$(cat "$case_dir/fixtures/pr-context.md.txt")"
expect "$(has "Released by the owner's HITL session" "$context")" "refresh writes a comment as it stood at the merge"
expect "$(($(has "a reason added after the merge" "$context") == 0))" "refresh leaves out a comment edit made after the merge"
expect "$(($(has "known only as edited after it" "$context") == 0))" \
  "refresh leaves out a comment with no revision from before the merge"
expect "$(has "comments 1 of 4, 2 edited after the merge" "$(cat "$case_dir/fixtures/issue-revisions.tsv")")" \
  "refresh records the comments edited after the merge"

jq '.data.repository.pullRequest.mergedAt = "2026-10-01T00:00:00Z"' "$HERE/fixtures/revert-cases-issues.json" >"$ANSWER"
(cd "$REPO" && bash "$CASES" refresh "$B" "$D" revert-2-add-x >/dev/null)
context="$(cat "$case_dir/fixtures/pr-context.md.txt")"
expect "$(has "## Closing issue melodic-software/claude-code-plugins#6604: Concise skills rollout" "$context")" \
  "refresh keeps the heading of an issue whose body has no revision from before the merge"
expect "$(($(has "Part of #6476" "$context") == 0))" "refresh leaves out a body with no revision from before the merge"
expect "$(has "#6604${T}2026-10-01T00:00:00Z${T}body left out, edited after the merge with no earlier revision${T}" \
  "$(cat "$case_dir/fixtures/issue-revisions.tsv")")" "refresh records the body it left out"

mkdir -p "$REPO/lib" "$REPO/pkg" "$REPO/callers" "$REPO/tests" "$REPO/z"
printf 'export const a = 1;\n' >"$REPO/lib/core.mjs"
printf 'x=1\n' >"$REPO/lib/env.sh"
printf 'A = 1\n' >"$REPO/pkg/mod.py"
printf 'export const s = 1;\n' >"$REPO/lib/solo.mjs"
printf 'import { a } from "../lib/core.mjs";\n' >"$REPO/callers/from.mjs"
printf 'const m = await import(new URL("../lib/core.mjs", import.meta.url).href);\n' >"$REPO/callers/dynamic.mjs"
printf "const c = require('../lib/core');\n" >"$REPO/callers/require.cjs"
printf '. ../lib/env.sh\n' >"$REPO/callers/run.sh"
printf 'from .mod import A\n' >"$REPO/pkg/use.py"
printf '// lib/core.mjs is read by from.mjs\nimport x from "./core.mjs";\n' >"$REPO/callers/mentions.mjs"
printf 'import { a } from "./from.mjs";\n' >"$REPO/callers/second.mjs"
printf 'import { a } from "../lib/core.mjs";\n' >"$REPO/callers/core-users.test.mjs"
printf 'import { s } from "../lib/solo.mjs";\n' >"$REPO/tests/solo.test.mjs"
for n in $(seq -w 1 20); do printf 'import { a } from "../lib/core.mjs";\n' >"$REPO/z/$n.mjs"; done
g add -A
g commit -q -m "chore: seed the importers (#18)"
printf 'export const a = 1;\nexport const b = 2;\n' >"$REPO/lib/core.mjs"
printf 'x=1\ny=2\n' >"$REPO/lib/env.sh"
printf 'A = 1\nB = 2\n' >"$REPO/pkg/mod.py"
g add -A
g commit -q -m "feat: add b (#19)"
I="$(g rev-parse HEAD)"
U="$(commit lib/core.mjs 'export const a = 1;\n' "revert: feat: add b (#20)")"
S="$(commit lib/solo.mjs 'export const s = 1;\nexport const t = 2;\n' "feat: add t (#21)")"
W="$(commit lib/solo.mjs 'export const s = 1;\n' "revert: feat: add t (#22)")"

importers_dir="$(cd "$REPO" && bash "$CASES" build "$I" "$U" add-b)"
expect "$?" "build exits 0 for a change other files import"
history="$(cat "$importers_dir/fixtures/history.tsv")"
blob="$(g rev-parse "$I:callers/from.mjs")"
expect "$(has "base${T}$(g rev-parse "$I^")${T}callers/from.mjs${T}${blob}${T}100644" "$history")" \
  "build stages an unchanged importer as a base row"
expect "$(has "head${T}${I}${T}callers/from.mjs${T}${blob}${T}100644" "$history")" \
  "build stages the importer's head row with the same blob"
for path in callers/dynamic.mjs callers/require.cjs callers/run.sh pkg/use.py lib/env.sh pkg/mod.py; do
  expect "$(has "head${T}${I}${T}${path}${T}" "$history")" "build stages $path"
done
for path in callers/mentions.mjs callers/second.mjs callers/core-users.test.mjs z/16.mjs; do
  expect "$(($(has "${T}${path}${T}" "$history") == 0))" "build leaves out $path"
done
expect "$(same "$(grep -c "^head${T}${I}${T}z/" <<<"$history")" 15)" \
  "build stages importers in path order up to the cap of 20"
expect "$(has "; 5 more files that import them are left out." "$(cat "$importers_dir/fixtures/pr-context.md.txt")")" \
  "pr-context.md.txt counts the importers the cap left out"
sed 's/^# confirmed-by: pending.*/# confirmed-by: verifier-agent/' "$importers_dir/case.yaml" >"$WORK/case.yaml"
mv "$WORK/case.yaml" "$importers_dir/case.yaml"
mkdir -p "$WORK/ws-importers"
(cd "$WORK/ws-importers" && bash "$importers_dir/scaffold.sh")
expect "$(same "$(git -C "$WORK/ws-importers" show main:callers/from.mjs)$(git -C "$WORK/ws-importers" show change:callers/from.mjs)" \
  "$(g show "$I:callers/from.mjs")$(g show "$I:callers/from.mjs")")" "scaffold puts an importer on main and on change"
expect "$(($(has "callers/from.mjs" "$(cat "$WORK/ws-importers/.claude-lane/pr.diff")") == 0))" \
  "an importer stays out of the pull request's diff"
solo_dir="$(cd "$REPO" && bash "$CASES" build "$S" "$W" add-t)"
expect "$(has "head${T}${S}${T}tests/solo.test.mjs${T}" "$(cat "$solo_dir/fixtures/history.tsv")")" \
  "build stages an importing test file when no other file imports the change"

mkdir -p "$REPO/app" "$REPO/z2"
printf 'export const d = 1;\n' >"$REPO/lib/dep.mjs"
printf 'import { d } from "./dep.mjs";\nexport const h = d;\n' >"$REPO/lib/helper.mjs"
printf 'export const o = 1;\n' >"$REPO/lib/old.mjs"
printf 'module.exports = 1;\n' >"$REPO/lib/noext.cjs"
printf 'export const t = 1;\n' >"$REPO/tests/helper.mjs"
for n in $(seq -w 1 20); do printf 'export const v = 1;\n' >"$REPO/z2/$n.mjs"; done
printf 'import { o } from "../lib/old.mjs";\n' >"$REPO/app/main.mjs"
g add -A
g commit -q -m "chore: seed the imported files (#22)"
{
  printf 'import { h } from "../lib/helper.mjs";\nimport { d } from "../lib/dep.mjs";\n'
  printf "const n = require('../lib/noext');\nimport { t } from \"../tests/helper.mjs\";\n"
  for n in $(seq -w 1 20); do printf 'import { v } from "../z2/%s.mjs";\n' "$n"; done
} >"$REPO/app/main.mjs"
printf 'export const d = 2;\n' >"$REPO/lib/dep.mjs"
g add -A
g commit -q -m "feat: import helpers (#23)"
K="$(g rev-parse HEAD)"
L="$(commit app/main.mjs 'import { o } from "../lib/old.mjs";\n' "revert: feat: import helpers (#24)")"
imports_dir="$(cd "$REPO" && bash "$CASES" build "$K" "$L" import-helpers)"
expect "$?" "build exits 0 for a change that imports other files"
history="$(cat "$imports_dir/fixtures/history.tsv")"
context="$(cat "$imports_dir/fixtures/pr-context.md.txt")"
blob="$(g rev-parse "$K:lib/noext.cjs")"
expect "$(has "base${T}$(g rev-parse "$K^")${T}lib/noext.cjs${T}${blob}${T}100644" "$history")" \
  "build stages an unchanged file a changed file imports as a base row"
expect "$(has "head${T}${K}${T}lib/noext.cjs${T}${blob}${T}100644" "$history")" \
  "build stages the imported file's head row with the same blob"
expect "$(has "head${T}${K}${T}lib/old.mjs${T}" "$history")" \
  "build stages a file the changed file imported only before the change"
expect "$(same "$(grep -c "^head${T}${K}${T}lib/dep.mjs${T}" <<<"$history")" 1)" \
  "build stages a changed file the change imports once"
expect "$(same "$(grep -c "^head${T}${K}${T}lib/helper.mjs${T}" <<<"$history")" 1)" \
  "build stages a file that both imports the change and is imported by it once"
expect "$(($(has "${T}tests/helper.mjs${T}" "$history") == 0))" \
  "build leaves out an imported test file when other imported files are found"
expect "$(same "$(grep -c "^head${T}${K}${T}z2/" <<<"$history")" 18)" \
  "build stages imported files in path order up to the cap of 20"
expect "$(has "; unchanged files they import, lib/noext.cjs lib/old.mjs z2/01.mjs" "$context")" \
  "pr-context.md.txt names the imported files staged"
expect "$(has "; 2 more files they import are left out." "$context")" \
  "pr-context.md.txt counts the imported files the cap left out"

printf '#!/usr/bin/env bash\nexit 1\n' >"$WORK/gh-fail"
chmod +x "$WORK/gh-fail"
(cd "$REPO" && GH="$WORK/gh-fail" bash "$CASES" build "$F" "$G" tweak-y) 2>/dev/null
code=$?
expect "$((code != 2))" "build exits 2 when the closing issues cannot be read"
expect "$(($(find "$EVALS" -maxdepth 1 -name 'revert-5-*' | grep -c .) != 0))" "build writes no case when the closing issues cannot be read"

mv "$case_dir/fixtures" "$WORK/fixtures-aside"
mkdir -p "$WORK/nofixtures"
(cd "$WORK/nofixtures" && bash "$case_dir/scaffold.sh") 2>"$WORK/err"
code=$?
expect "$((code != 2))" "scaffold exits 2 when the case has no fixtures directory"
expect "$(has "no fixtures for revert-2-add-x" "$(cat "$WORK/err")")" "scaffold names the case it has no fixtures for"
mv "$WORK/fixtures-aside" "$case_dir/fixtures"

if ! command -v node >/dev/null 2>&1; then
  echo "SKIP: node is not installed; grader and report not tested"
else
  pattern="$(sed -n "s/^pattern: '\(.*\)'$/\1/p" "$case_dir/graders/caught.md")"
  grade() { node -e 'process.exit(new RegExp(process.argv[1], "i").test(process.argv[2]) ? 0 : 1)' "$pattern" "$1"; }
  grade "| 1 | Blocking | app.sh:3 - echo prints an unset variable |"
  expect "$?" "grader passes a finding on a reverted line"
  grade "app.sh:4 - fine"
  code=$?
  expect "$((code != 1))" "grader fails a finding on another line"
  grade "myapp.sh:3 - unset variable"
  code=$?
  expect "$((code != 1))" "grader fails a finding on another file with the same suffix"

  cat >"$WORK/result.json" <<'JSON'
{"partial": false, "cases": [
  {"name": "revert-2-add-x", "arms": {"with": [{"passed": true, "error": null}]}},
  {"name": "revert-5-tweak-y", "arms": {"with": [{"passed": false, "error": null}]}},
  {"name": "revert-9-add-z", "arms": {"with": [{"passed": true, "error": "timeout"}]}},
  {"name": "recall-other", "arms": {"with": [{"passed": true, "error": null}]}}
]}
JSON
  out="$(bash "$CASES" report "$WORK/result.json")"
  expect "$?" "report exits 0"
  expect "$(has "caught${T}revert-2-add-x${T}1/1 runs" "$out")" "report marks a passing case caught"
  expect "$(has "missed${T}revert-5-tweak-y${T}0/1 runs" "$out")" "report marks a failing case missed"
  expect "$(has "not-comparable${T}revert-9-add-z" "$out")" "report sets aside a run with an error"
  expect "$(($(has "recall-other" "$out") == 0))" "report ignores other cases"
  expect "$(has "total${T}caught 1 of 2, 1 not comparable${T}indicative only: fewer than 5 cases" "$out")" \
    "report totals the comparable cases and marks a small set indicative"

  printf '{"partial": true, "partialReason": "cost_ceiling", "cases": []}\n' >"$WORK/partial.json"
  bash "$CASES" report "$WORK/partial.json" >/dev/null
  code=$?
  expect "$((code != 1))" "report on a partial run exits 1"
fi

bash "$CASES" frobnicate 2>/dev/null
code=$?
expect "$((code != 2))" "an unknown command exits 2"

if [[ $fails -eq 0 ]]; then
  echo "revert-cases.sh tests passed."
else
  echo "revert-cases.sh tests failed." >&2
fi
exit "$fails"
