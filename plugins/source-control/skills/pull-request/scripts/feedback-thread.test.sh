#!/usr/bin/env bash
# shellcheck disable=SC2016  # backticks and $vars are literal fixture text

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/feedback-thread.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=plugins/source-control/scripts/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/scripts/test-helpers.sh"

command -v jq >/dev/null 2>&1 || skip_suite "jq not installed"

HEAD=$(printf 'a%.0s' {1..40})
OLD=$(printf 'b%.0s' {1..40})
FIX=$(printf 'f%.0s' {1..40})
TOKEN=ghs_secretlanetoken1234567890
SEG=$(printf 'FAKE-not_a_token%.0s' {1..10})
STATELESS="ghs""_123456_$SEG.$SEG.$SEG"
JSEG=$(printf 'eyJGAKEnotAtoken%.0s' {1..10})
JWT_TOKEN="ghs""_$JSEG.$JSEG.$JSEG"

mkdir -p "$TEST_TMPDIR/bin"
cat >"$TEST_TMPDIR/bin/gh" <<'STUB_EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$STUB/calls"
echo "gh-stub: unrouted $*" >&2
exit 1
STUB_EOF
chmod +x "$TEST_TMPDIR/bin/gh"

fixture_git() {
  GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null git -C "$STUB/ws" -c user.email=t@example.com -c user.name=t -c commit.gpgsign=false "$@"
}

setup() {
  STUB=$(mktemp -d "$TEST_TMPDIR/case.XXXXXX") || exit 2
  export STUB
  mkdir -p "$STUB/scratch" "$STUB/ws/src" "$STUB/ws/docs" "$STUB/ws/.github"
  : >"$STUB/calls"
  echo 'x' >"$STUB/ws/src/a.js"
  echo 'y' >"$STUB/ws/docs/b.md"
  echo 'z' >"$STUB/ws/src/other.js"
  echo 'w' >"$STUB/ws/.github/x.yml"
  echo 'ignored.log' >"$STUB/ws/.gitignore"
  fixture_git init -q -b main
  fixture_git add -A
  fixture_git commit -q -m head
  echo /.lane/ >>"$STUB/ws/.git/info/exclude"
  cat >"$STUB/threads.json" <<EOF
{"version":1,"repository":"o/r","pr":42,"head_sha":"$HEAD",
 "threads":[
  {"id":"PRRT_a","path":"src/a.js","line":3,"review_commit":"$HEAD","is_outdated":false,"root_comment_id":100,"comments":[{"id":100,"body":"null deref at line 3"}]},
  {"id":"PRRT_b","path":"docs/b.md","line":1,"review_commit":"$OLD","is_outdated":true,"root_comment_id":200,"comments":[{"id":200,"body":"typo"}]}
 ]}
EOF
}

disposition() {
  printf '%s' "$1" >"$STUB/scratch/d.json"
}

run() {
  PATH="$TEST_TMPDIR/bin:$PATH" FEEDBACK_THREADS="$STUB/threads.json" FEEDBACK_LOG="$STUB/replies.jsonl" \
    FEEDBACK_SCRATCH="$STUB/scratch" FEEDBACK_WORKSPACE="$STUB/ws" \
    bash "$SCRIPT" "$@"
}

recorded() {
  if [[ -f $STUB/replies.jsonl ]]; then wc -l <"$STUB/replies.jsonl"; else echo 0; fi
}

setup
out=$(run list)
assert_eq "list prints the kept thread ids" "PRRT_a PRRT_b" "$(jq -r 'map(.id) | join(" ")' <<<"$out")"
assert_eq "list prints each thread's review commit" "$HEAD $OLD" "$(jq -r 'map(.review_commit) | join(" ")' <<<"$out")"
assert_eq "list prints each thread's outdated state" "false true" "$(jq -r 'map(.is_outdated | tostring) | join(" ")' <<<"$out")"

setup
run check-paths src/a.js docs/b.md >/dev/null 2>&1
assert_exit "check-paths allows paths kept threads name" 0 "$?"
run check-paths src/a.js src/other.js >/dev/null 2>&1
assert_exit "check-paths refuses a path no kept thread names" 1 "$?"
jq '.threads += [{"id":"PRRT_g","path":".github/workflows/ci.yml","root_comment_id":300,"comments":[]},
  {"id":"PRRT_G","path":".GITHUB/WORKFLOWS/x.yml","root_comment_id":301,"comments":[]},
  {"id":"PRRT_s","path":".github/scripts/x.mjs","root_comment_id":302,"comments":[]}]' "$STUB/threads.json" >"$STUB/t2" &&
  mv "$STUB/t2" "$STUB/threads.json"
run check-paths .github/workflows/ci.yml >/dev/null 2>&1
assert_exit "check-paths refuses .github/workflows/ even when a thread names it" 1 "$?"
run check-paths .GITHUB/WORKFLOWS/x.yml >/dev/null 2>&1
assert_exit "check-paths refuses .github/workflows/ in any letter case" 1 "$?"
run check-paths .github/workflows/ci.test.yml >/dev/null 2>&1
assert_exit "check-paths refuses a test file beside a .github/workflows/ thread path" 1 "$?"
run check-paths .github/scripts/x.mjs .github/scripts/x.test.mjs >/dev/null 2>&1
assert_exit "check-paths allows a .github/scripts/ thread path and a test file beside it" 0 "$?"

setup
jq '.threads += [{"id":"PRRT_e","path":"plugins/p/evals/c/case.yaml","root_comment_id":400,"comments":[]},
  {"id":"PRRT_s","path":"plugins/planning/surface/round.py","root_comment_id":401,"comments":[]}]' \
  "$STUB/threads.json" >"$STUB/t2" && mv "$STUB/t2" "$STUB/threads.json"
for path in plugins/p/evals/c/samples/y.json plugins/p/evals/c/samples/deep/z.json \
  plugins/p/evals/other/samples/y.json plugins/p/skills/s/SKILL.md plugins/p/evals/x.json \
  plugins/planning/README.md plugins/planning/surface/test_round.py plugins/planning/surface/round_test.py src/a.test.js src/a.spec.ts \
  plugins/q/evals/c/samples/y.json plugins/q/skills/s/evals/c/case.yaml \
  plugins/p/hooks/hooks.json plugins/p/.claude-plugin/plugin.json plugins/p/AGENTS.md \
  plugins/p/skills/s/CLAUDE.md plugins/p/.claude/rules/r.md \
  plugins/p/scripts/run.sh plugins/p/lib/X.TS plugins/planning/surface/helper.py plugins/planning/test_round.py; do
  run check-paths "$path" >/dev/null 2>&1
  assert_exit "check-paths allows $path" 0 "$?"
done
for path in plugins/q/README.md plugins/q/evals/c/package.json plugins/pp/README.md plugins/README.md \
  plugins/p/.claude/settings.json plugins/p/package.json \
  src/lib/a.test.js src/helper.js src/test_a.sh test_root.py \
  "plugins/p/evals/c/$(printf '%0.s../' 1 2 3 4).github/workflows/x.yml" plugins/p/evals/c/./y.json plugins/p/evals/c//y.json \
  /src/a.js ./src/a.js; do
  run check-paths "$path" >/dev/null 2>&1
  assert_exit "check-paths refuses $path" 1 "$?"
done

setup
mkdir -p "$STUB/ws/.github/workflows"
echo 'c' >"$STUB/ws/.github/workflows/ci.yml"
fixture_git add -A
fixture_git commit -q -m more
run check-paths src/other.js >/dev/null 2>&1
assert_exit "check-paths refuses a file the pull request changes when pr_paths does not list it" 1 "$?"
jq '.pr_paths = ["src/other.js", "src/new.js", ".github/workflows/ci.yml"]' \
  "$STUB/threads.json" >"$STUB/t2" && mv "$STUB/t2" "$STUB/threads.json"
run check-paths src/other.js >/dev/null 2>&1
assert_exit "check-paths allows a file pr_paths lists, outside every thread's own scope" 0 "$?"
ln -s a.js "$STUB/ws/src/link.js"
fixture_git add -A
fixture_git commit -q -m link
jq '.pr_paths += ["src/link.js"]' "$STUB/threads.json" >"$STUB/t2" && mv "$STUB/t2" "$STUB/threads.json"
for path in src/new.js .github/workflows/ci.yml src/helper.js src/link.js; do
  run check-paths "$path" >/dev/null 2>&1
  assert_exit "check-paths refuses $path with pr_paths set" 1 "$?"
done
echo 'fixed' >"$STUB/ws/src/other.js"
disposition '{"disposition":"VALID","evidence":["src/other.js:1"],"fix_sha":"","note":"fixed in src/other.js"}'
run record PRRT_a "$STUB/scratch/d.json" >/dev/null 2>&1
assert_exit "record takes a VALID fix made in a pr_paths file" 0 "$?"

setup
mkdir -p "$STUB/ws/plugins/a/hooks" "$STUB/ws/lib" "$STUB/ws/.github/workflows"
echo 'h' >"$STUB/ws/plugins/a/hooks/hook-utils.sh"
echo 'r' >"$STUB/ws/plugins/a/README.md"
echo 'h' >"$STUB/ws/lib/hook-utils.sh"
echo 'c' >"$STUB/ws/.github/workflows/ci.yml"
fixture_git add -A && fixture_git commit -q -m copies
jq '.pr_paths = ["lib/hook-utils.sh", "plugins/t/skills/s/SKILL.md"] | .copy_paths = ["plugins/a/hooks/hook-utils.sh", ".github/workflows/ci.yml"]' \
  "$STUB/threads.json" >"$STUB/t2" && mv "$STUB/t2" "$STUB/threads.json"
for path in plugins/a/hooks/hook-utils.sh plugins/t/hooks/hooks.json plugins/t/skills/u/scripts/new.py; do
  run check-paths "$path" >/dev/null 2>&1
  assert_exit "check-paths allows $path through pr_paths or copy_paths" 0 "$?"
done
for path in plugins/a/README.md plugins/a/hooks/other.sh plugins/t/package.json .github/workflows/ci.yml; do
  run check-paths "$path" >/dev/null 2>&1
  assert_exit "check-paths refuses $path with pr_paths and copy_paths set" 1 "$?"
done
jq '.copy_paths = []' "$STUB/threads.json" >"$STUB/t2" && mv "$STUB/t2" "$STUB/threads.json"
run check-paths plugins/a/hooks/hook-utils.sh >/dev/null 2>&1
assert_exit "check-paths refuses a shared copy copy_paths does not list" 1 "$?"

setup
T=plugins/knowledge/skills/video-digest/extraction/transcript
run check-paths "$T/run-transcript.js" >/dev/null 2>&1
assert_exit "check-paths refuses a .js file no thread names" 1 "$?"
jq --arg t "$T" '.threads += [{"id":"PRRT_n","path":($t + "/write-transcript.js"),"root_comment_id":500,"comments":[],
  "named_paths":[($t + "/run-transcript.js"), "plugins/other/x.js", ".github/workflows/x.yml",
    "plugins/knowledge/AGENTS.md", "plugins/knowledge/hooks/guard.sh", "plugins/knowledge/.claude-plugin/plugin.json",
    "plugins/knowledge/.mcp.json", "plugins/knowledge/skills/s/CLAUDE.md", "plugins/knowledge/.claude/settings.json",
    "plugins/knowledge/../other/x.js", "plugins/knowledge/a b.js"]}]' \
  "$STUB/threads.json" >"$STUB/t2" && mv "$STUB/t2" "$STUB/threads.json"
run check-paths "$T/run-transcript.js" >/dev/null 2>&1
assert_exit "check-paths allows a same-plugin file a fix request named" 0 "$?"
for path in plugins/knowledge/AGENTS.md plugins/knowledge/hooks/guard.sh plugins/knowledge/.claude-plugin/plugin.json \
  plugins/knowledge/.mcp.json plugins/knowledge/skills/s/CLAUDE.md "$T/run-watch.js"; do
  run check-paths "$path" >/dev/null 2>&1
  assert_exit "check-paths allows named $path" 0 "$?"
done
for path in plugins/other/x.js .github/workflows/x.yml \
  plugins/knowledge/.claude/settings.json plugins/knowledge/../other/x.js "plugins/knowledge/a b.js"; do
  run check-paths "$path" >/dev/null 2>&1
  assert_exit "check-paths refuses named $path" 1 "$?"
done

for path in plugins/knowledge/README.md plugins/knowledge/monitors/monitors.json plugins/knowledge/bin/tool plugins/knowledge/.lsp.json \
  plugins/knowledge/lib/x.cjs plugins/knowledge/lib/x.ps1; do
  run check-paths "$path" >/dev/null 2>&1
  assert_exit "check-paths allows $path in the named thread's plugin" 0 "$?"
done
for path in plugins/knowledge/package-lock.json "plugins/knowledge/hooKs/hooks.json" "plugins/knowledge/AGENTſ.md"; do
  run check-paths "$path" >/dev/null 2>&1
  assert_exit "check-paths refuses $path" 1 "$?"
done

setup
mkdir -p "$STUB/ws/plugins/p" "$STUB/ws/.changes/p" "$STUB/ws/.changes/q"
echo 's' >"$STUB/ws/plugins/p/x.sh"
echo 'old' >"$STUB/ws/.changes/p/old.md"
fixture_git add -A && fixture_git commit -q -m fragments
echo 'staged' >"$STUB/ws/.changes/p/staged.md"
fixture_git add -- .changes/p/staged.md
echo 'new' >"$STUB/ws/.changes/p/untracked.md"
mkdir "$STUB/ws/.changes/p/dir.md"
ln -s old.md "$STUB/ws/.changes/p/link.md"
jq '.threads += [{"id":"PRRT_p","path":"plugins/p/x.sh","root_comment_id":600,"comments":[]}]
  | .pr_paths = ["plugins/t/README.md"] | .copy_paths = ["plugins/c/hooks/u.sh"]' \
  "$STUB/threads.json" >"$STUB/t2" && mv "$STUB/t2" "$STUB/threads.json"
for path in .changes/p/new.md .changes/p/untracked.md .changes/t/fix-a.md .changes/c/fix-b.md; do
  run check-paths "$path" >/dev/null 2>&1
  assert_exit "check-paths allows the new in-scope fragment $path" 0 "$?"
done
for path in .changes/p/old.md .changes/p/staged.md .changes/p/link.md .changes/p/dir.md .changes/q/new.md \
  .changes/pp/new.md .changes/p/sub/new.md .changes/p/new.txt .changes/p/new.MD .changes/p/.md .changes/new.md \
  .changes/p/new.md/x.md .changes/../plugins/q/x.md .changes/./p/new.md; do
  run check-paths "$path" >/dev/null 2>&1
  assert_exit "check-paths refuses the fragment path $path" 1 "$?"
done
rm "$STUB/ws/.changes/p/link.md" && rmdir "$STUB/ws/.changes/p/dir.md"
fixture_git rm -q --cached -- .changes/p/staged.md && rm "$STUB/ws/.changes/p/staged.md"
echo 'fixed' >"$STUB/ws/plugins/p/x.sh"
disposition '{"disposition":"VALID","evidence":["plugins/p/x.sh:1"],"fix_sha":"","note":"Fixed it with a fragment."}'
run record PRRT_p "$STUB/scratch/d.json" >/dev/null 2>&1
assert_exit "record takes a VALID fix with a new in-scope .changes/ fragment" 0 "$?"
echo 'edited' >"$STUB/ws/.changes/p/old.md"
run record PRRT_a "$STUB/scratch/d.json" >/dev/null 2>&1
assert_exit "record refuses a VALID fix that edits an existing .changes/ fragment" 1 "$?"

setup
echo 'guarded' >"$STUB/ws/src/a.js"
mkdir -p "$STUB/ws/.lane/scratch"
echo 'state' >"$STUB/ws/.lane/scratch/notes.txt"
echo 'log' >"$STUB/ws/ignored.log"
disposition '{"disposition":"VALID","evidence":["src/a.js:3"],"fix_sha":"","note":"Guarded the null case."}'
out=$(run record PRRT_a "$STUB/scratch/d.json" 2>&1)
assert_exit "a VALID record of an in-scope uncommitted fix succeeds" 0 "$?"
assert_eq "the replies file holds the disposition as written, keyed by thread" \
  '{"thread":"PRRT_a","disposition":"VALID","evidence":["src/a.js:3"],"fix_sha":"","note":"Guarded the null case."}' \
  "$(cat "$STUB/replies.jsonl")"
assert_eq "a VALID record makes no GitHub call" 0 "$(wc -l <"$STUB/calls")"
assert_contains "the tool says the reply job posts it" "$out" "reply job posts it"
run record PRRT_a "$STUB/scratch/d.json" >/dev/null 2>&1
assert_exit "a second record on the same thread is refused" 1 "$?"
assert_eq "the refused second record appends nothing" 1 "$(recorded)"
setup
echo 'guarded' >"$STUB/ws/src/a.js"
: >"$STUB/ws/package.json"
: >"$STUB/ws/.env"
disposition '{"disposition":"VALID","evidence":["src/a.js:3"],"fix_sha":"","note":"fixed"}'
run record PRRT_a "$STUB/scratch/d.json" >/dev/null 2>&1
assert_exit "untracked empty scrub stubs do not refuse the VALID record" 0 "$?"
setup
echo 'guarded' >"$STUB/ws/src/a.js"
echo 'TOKEN=x' >"$STUB/ws/.env"
run record PRRT_a "$STUB/scratch/d.json" >/dev/null 2>&1
assert_exit "a scrub-stub name with content refuses the VALID record" 1 "$?"
setup
echo 'guarded' >"$STUB/ws/src/a.js"
mkdir -p "$STUB/ws/src/nested" && : >"$STUB/ws/src/nested/package.json"
run record PRRT_a "$STUB/scratch/d.json" >/dev/null 2>&1
assert_exit "an empty stub name below the top of the checkout refuses the VALID record" 1 "$?"
setup
mkdir -p "$STUB/ws/plugins/p/.claude-plugin" "$STUB/ws/plugins/p/hooks"
echo 'r' >"$STUB/ws/plugins/p/README.md"
echo '{}' >"$STUB/ws/plugins/p/.claude-plugin/plugin.json"
echo '{}' >"$STUB/ws/plugins/p/hooks/hooks.json"
echo 'a' >"$STUB/ws/plugins/p/AGENTS.md"
echo 'n' >"$STUB/ws/plugins/p/notes.md"
fixture_git add -A && fixture_git commit -q -m plugin
jq '.threads = [{"id":"PRRT_p","path":"plugins/p/README.md","line":1,"review_commit":.head_sha,"root_comment_id":300,"comments":[{"id":300,"body":"x"}]}]' "$STUB/threads.json" >"$STUB/t2.json" && mv "$STUB/t2.json" "$STUB/threads.json"
for path in plugins/p/.claude-plugin/plugin.json plugins/p/hooks/hooks.json plugins/p/AGENTS.md; do
  run check-paths "$path" >/dev/null 2>&1
  assert_exit "check-paths allows $path through the plugin-wide scope" 0 "$?"
done
run check-paths plugins/p/notes.md >/dev/null 2>&1
assert_exit "check-paths allows a plain file in the thread's plugin" 0 "$?"
if bwrap --bind / / --dev /dev true 2>/dev/null; then
  setup
  echo 'guarded' >"$STUB/ws/src/a.js"
  : >"$STUB/ws/.bash_profile"
  disposition '{"disposition":"VALID","evidence":["src/a.js:3"],"fix_sha":"","note":"fixed"}'
  PATH="$TEST_TMPDIR/bin:$PATH" FEEDBACK_THREADS="$STUB/threads.json" FEEDBACK_LOG="$STUB/replies.jsonl" \
    FEEDBACK_SCRATCH="$STUB/scratch" FEEDBACK_WORKSPACE="$STUB/ws" \
    bwrap --bind / / --dev /dev --ro-bind /dev/null "$STUB/ws/.bash_profile" \
    bash "$SCRIPT" record PRRT_a "$STUB/scratch/d.json" >/dev/null 2>&1
  assert_exit "a sandbox /dev/null mask over a dotfile does not refuse the VALID record" 0 "$?"
fi
setup
echo 'guarded' >"$STUB/ws/src/a.js"
ln -s /dev/null "$STUB/ws/.bash_profile"
disposition '{"disposition":"VALID","evidence":["src/a.js:3"],"fix_sha":"","note":"fixed"}'
run record PRRT_a "$STUB/scratch/d.json" >/dev/null 2>&1
assert_exit "an untracked symlink to /dev/null refuses the VALID record" 1 "$?"

setup
disposition '{"disposition":"VALID","evidence":["src/a.js:3"],"note":"fix_sha left out"}'
run record PRRT_a "$STUB/scratch/d.json" >/dev/null 2>&1
assert_exit "a VALID record with fix_sha left out succeeds" 0 "$?"
assert_eq "a left-out fix_sha is recorded empty" '' "$(jq -r .fix_sha "$STUB/replies.jsonl")"

setup
disposition '{"disposition":"INCORRECT","evidence":["src/a.js:3","docs/b.md:1"],"note":"Line 3 is guarded at src/a.js:2."}'
run record PRRT_a "$STUB/scratch/d.json" >/dev/null 2>&1
assert_exit "an INCORRECT record succeeds" 0 "$?"
disposition '{"disposition":"UNCERTAIN","note":"Needs the vendor docs to settle."}'
run record PRRT_b "$STUB/scratch/d.json" >/dev/null 2>&1
assert_exit "an UNCERTAIN record with no evidence succeeds" 0 "$?"
assert_eq "both are recorded in order" "INCORRECT UNCERTAIN" "$(jq -rs 'map(.disposition) | join(" ")' "$STUB/replies.jsonl")"
assert_eq "INCORRECT and UNCERTAIN make no API call" 0 "$(wc -l <"$STUB/calls")"

setup
disposition "{\"disposition\":\"UNCERTAIN\",\"note\":\"The fixture uses ghs_job; see $FIX.\"}"
run record PRRT_a "$STUB/scratch/d.json" >/dev/null 2>&1
assert_exit "a note naming a token placeholder and a commit sha is recorded" 0 "$?"
assert_eq "the placeholder note record makes no API call" 0 "$(wc -l <"$STUB/calls")"

setup
note=$(printf '😀%.0s' {1..2000})
disposition "{\"disposition\":\"INCORRECT\",\"evidence\":[\"src/a.js:3\"],\"note\":\"$note\"}"
run record PRRT_a "$STUB/scratch/d.json" >/dev/null 2>&1
assert_exit "a note of exactly 2000 emoji is recorded" 0 "$?"
setup
disposition "{\"disposition\":\"INCORRECT\",\"evidence\":[\"src/a.js:3\"],\"note\":\"${note}😀\"}"
run record PRRT_a "$STUB/scratch/d.json" >/dev/null 2>&1
assert_exit "a note of 2001 emoji is refused" 1 "$?"

for edit in 'echo f >"$STUB/ws/src/other.js"' 'mkdir -p "$STUB/ws/.github/workflows" && echo f >"$STUB/ws/.github/workflows/release.yml"' \
  'mkdir -p "$STUB/ws/.GitHub" && echo f >"$STUB/ws/.GitHub/CODEOWNERS"' \
  'echo f >"$STUB/ws/src/new.js"' 'rm "$STUB/ws/src/other.js"'; do
  setup
  echo 'guarded' >"$STUB/ws/src/a.js"
  eval "$edit"
  disposition '{"disposition":"VALID","evidence":["src/a.js:3"],"fix_sha":"","note":"fixed"}'
  run record PRRT_a "$STUB/scratch/d.json" >/dev/null 2>&1
  assert_exit "a working tree that also runs $edit refuses the VALID record" 1 "$?"
  assert_eq "nothing is recorded after $edit" 0 "$(recorded)"
done
setup
fixture_git mv .github/x.yml src/b.js
disposition '{"disposition":"VALID","evidence":["src/a.js:3"],"fix_sha":"","note":"fixed"}'
run record PRRT_a "$STUB/scratch/d.json" >/dev/null 2>&1
assert_exit "a rename out of .github/ refuses the VALID record" 1 "$?"
assert_eq "a refused VALID record makes no GitHub call" 0 "$(wc -l <"$STUB/calls")"

setup
rm -rf "$STUB/ws/.git"
disposition '{"disposition":"VALID","evidence":["src/a.js:3"],"fix_sha":"","note":"fixed"}'
run record PRRT_a "$STUB/scratch/d.json" >/dev/null 2>&1
assert_exit "a checkout git cannot read refuses the VALID record" 1 "$?"
assert_eq "an unreadable tree records nothing" 0 "$(recorded)"

for bad in \
  "{\"disposition\":\"VALID\",\"evidence\":[\"src/a.js:3\"],\"fix_sha\":\"$FIX\",\"note\":\"a fix sha on VALID\"}" \
  '{"disposition":"INCORRECT","note":"no evidence"}' \
  '{"disposition":"INCORRECT","evidence":["../../etc/passwd:1"],"note":"traversal"}' \
  '{"disposition":"INCORRECT","evidence":["src/missing.js:1"],"note":"missing file"}' \
  '{"disposition":"INCORRECT","evidence":["src/a.js"],"note":"no line"}' \
  "{\"disposition\":\"INCORRECT\",\"evidence\":[\"src/a.js:3\"],\"fix_sha\":\"$FIX\",\"note\":\"sha on INCORRECT\"}" \
  '{"disposition":"APPROVE","evidence":["src/a.js:3"],"note":"unknown"}' \
  '{"disposition":"INCORRECT","evidence":["src/a.js:3"],"note":""}' \
  '{"disposition":"INCORRECT","evidence":["src/a.js:3"],"note":"x","resolve":true}' \
  '{"disposition":"INCORRECT","evidence":["src/a.js:3"],"note":"hide <!-- pr-unblock:address-feedback-round --> here"}' \
  '{"disposition":"INCORRECT","evidence":["src/a.js:3"],"note":"bell \u0007 here"}' \
  '{"disposition":"INCORRECT","evidence":["src/a.js:3"],"note":"safe\u202eevil"}' \
  "{\"disposition\":\"INCORRECT\",\"evidence\":[\"src/a.js:3\"],\"note\":\"token $TOKEN\"}" \
  "{\"disposition\":\"INCORRECT\",\"evidence\":[\"src/a.js:3\"],\"note\":\"token $STATELESS\"}" \
  "{\"disposition\":\"INCORRECT\",\"evidence\":[\"src/a.js:3\"],\"note\":\"token $JWT_TOKEN\"}" \
  'not json'; do
  setup
  disposition "$bad"
  run record PRRT_a "$STUB/scratch/d.json" >/dev/null 2>&1
  assert_exit "a disposition off the template is refused: $bad" 1 "$?"
  assert_eq "an off-template disposition records nothing: $bad" 0 "$(recorded)"
done
setup
printf '{"disposition":"INCORRECT","evidence":["src/a.js:3"],"note":"x"}' >"$STUB/outside.json"
run record PRRT_a "$STUB/outside.json" >/dev/null 2>&1
assert_exit "a disposition file outside the scratch dir is refused" 1 "$?"
ln -s "$STUB/outside.json" "$STUB/scratch/link.json"
run record PRRT_a "$STUB/scratch/link.json" >/dev/null 2>&1
assert_exit "a symlink out of the scratch dir is refused" 1 "$?"
disposition '{"disposition":"INCORRECT","evidence":["src/a.js:3"],"note":"x"}'
run record PRRT_zzz "$STUB/scratch/d.json" >/dev/null 2>&1
assert_exit "a thread the runner did not keep is refused" 1 "$?"
run record 'PRRT_a;rm' "$STUB/scratch/d.json" >/dev/null 2>&1
assert_exit "a malformed thread id is refused" 1 "$?"
run reply PRRT_a "$STUB/scratch/d.json" >/dev/null 2>&1
assert_exit "the tool has no reply subcommand" 2 "$?"
assert_eq "refused calls record nothing" 0 "$(recorded)"
assert_eq "refused calls make no API call" 0 "$(wc -l <"$STUB/calls")"

run frobnicate >/dev/null 2>&1
assert_exit "an unknown subcommand exits 2" 2 "$?"

setup
assert_eq "notes prints [] in a thread round" "[]" "$(run notes | jq -c .)"
cat >"$STUB/threads.json" <<EOF
{"version":1,"repository":"o/r","pr":42,"head_sha":"$HEAD","threads":[],
 "verify_notes":[{"id":"VNOTE_1","head":"$OLD","path":"src/a.js","body":"note one"},{"id":"VNOTE_2","head":"$OLD","path":"docs/b.md","body":"note two"}]}
EOF
assert_eq "notes prints the FAIL's notes" '["VNOTE_1","VNOTE_2"]' "$(run notes | jq -c 'map(.id)')"
assert_eq "list prints no thread" "[]" "$(run list | jq -c .)"
run check-paths src/a.js docs/b.md >/dev/null 2>&1
assert_exit "a note's path is in scope" 0 "$?"
run check-paths src/other.js >/dev/null 2>&1
assert_exit "a path no note names is out of scope" 1 "$?"
disposition '{"disposition":"already-addressed","evidence":["docs/b.md:1"],"note":"The diff already fixes it."}'
run record VNOTE_2 "$STUB/scratch/d.json" >/dev/null 2>&1
assert_exit "an already-addressed note with evidence is recorded" 0 "$?"
echo 'guarded' >"$STUB/ws/src/a.js"
disposition '{"disposition":"VALID","evidence":["src/a.js:1"],"note":"Fixed."}'
run record VNOTE_1 "$STUB/scratch/d.json" >/dev/null 2>&1
assert_exit "a VALID note with its fix in scope is recorded" 0 "$?"
assert_eq "both notes are recorded, keyed by note id" '["VNOTE_2","VNOTE_1"]' "$(jq -sc 'map(.thread)' "$STUB/replies.jsonl")"
for bad in \
  '{"disposition":"already-addressed","evidence":[],"note":"x"}' \
  '{"disposition":"INCORRECT","evidence":["src/a.js:1"],"note":"x"}' \
  '{"disposition":"UNCERTAIN","note":"x"}'; do
  rm -f "$STUB/replies.jsonl"
  disposition "$bad"
  run record VNOTE_2 "$STUB/scratch/d.json" >/dev/null 2>&1
  assert_exit "a note refuses $bad" 1 "$?"
done
run record VNOTE_9 "$STUB/scratch/d.json" >/dev/null 2>&1
assert_exit "a note the round does not hold is refused" 1 "$?"
setup
disposition '{"disposition":"already-addressed","evidence":["src/a.js:3"],"note":"x"}'
run record PRRT_a "$STUB/scratch/d.json" >/dev/null 2>&1
assert_exit "a thread refuses already-addressed" 1 "$?"
assert_eq "the refused records append nothing" 0 "$(recorded)"

setup
assert_eq "issues prints [] when the thread file holds no closing issue" "[]" "$(run issues | jq -c .)"
disposition '{"disposition":"follow-up","evidence":["src/a.js:3"],"note":"Out of scope for the issue."}'
run record PRRT_a "$STUB/scratch/d.json" >/dev/null 2>&1
assert_exit "a thread not marked may_follow_up refuses follow-up" 1 "$?"
jq '.threads[0].may_follow_up = true | .closing_issues = [{"number":7,"url":"https://github.com/o/r/issues/7","body":"## Out of scope\n- new tests","comments":[]}]' \
  "$STUB/threads.json" >"$STUB/t2" && mv "$STUB/t2" "$STUB/threads.json"
assert_eq "issues prints each closing issue's number" "7" "$(run issues | jq -r 'map(.number) | join(" ")')"
run record PRRT_a "$STUB/scratch/d.json" >/dev/null 2>&1
assert_exit "a thread marked may_follow_up records follow-up" 0 "$?"
assert_eq "the follow-up reply is recorded as written" '{"thread":"PRRT_a","disposition":"follow-up","evidence":["src/a.js:3"],"fix_sha":"","note":"Out of scope for the issue."}' "$(jq -c . "$STUB/replies.jsonl")"
run record PRRT_b "$STUB/scratch/d.json" >/dev/null 2>&1
assert_exit "the other thread, not marked, still refuses follow-up" 1 "$?"

setup
body_file() {
  printf '%s' "$1" >"$STUB/scratch/body.json"
}
assert_eq "sections prints [] when the round offers none" "[]" "$(run sections | jq -c .)"
body_file '{"sections":[{"heading":"Verification","text":"Ran the suite."}]}'
run record-body "$STUB/scratch/body.json" >/dev/null 2>&1
assert_exit "record-body is refused when the round offers no section" 1 "$?"
jq '.body_sections = [{"heading":"Summary","text":"Old."},{"heading":"Verification","text":"Old run."}]' \
  "$STUB/threads.json" >"$STUB/t2" && mv "$STUB/t2" "$STUB/threads.json"
assert_eq "sections prints the offered headings" "Summary Verification" "$(run sections | jq -r 'map(.heading) | join(" ")')"
assert_eq "body prints [] when the thread file holds no view" "[]" "$(run body | jq -c .)"
jq '.body_view = [{"heading":"Summary","text":"Old.","truncated":false},{"heading":"Verification","text":"Old run.","truncated":false},{"heading":"Related","text":"None.","truncated":false}]' \
  "$STUB/threads.json" >"$STUB/t2" && mv "$STUB/t2" "$STUB/threads.json"
assert_eq "body prints every section, the last one sections leaves out included" "Summary Verification Related" "$(run body | jq -r 'map(.heading) | join(" ")')"
for bad in \
  '{"sections":[{"heading":"Related","text":"x"}]}' \
  '{"sections":[{"heading":"Verification","text":""}]}' \
  '{"sections":[{"heading":"Verification","text":"x"},{"heading":"Verification","text":"y"}]}' \
  '{"sections":[{"heading":"Verification","text":"x <!-- m -->"}]}' \
  "{\"sections\":[{\"heading\":\"Verification\",\"text\":\"leaks $TOKEN\"}]}" \
  '{"sections":[{"heading":"Verification","text":"x","extra":1}]}' \
  '{"sections":[]}'; do
  body_file "$bad"
  run record-body "$STUB/scratch/body.json" >/dev/null 2>&1
  assert_exit "record-body refuses $bad" 1 "$?"
done
assert_eq "the refused body records append nothing" 0 "$(recorded)"
body_file '{"sections":[{"heading":"Verification","text":"Ran the suite.\nLeft out: nothing"}]}'
run record-body "$STUB/scratch/body.json" >/dev/null 2>&1
assert_exit "record-body records text for an offered section" 0 "$?"
assert_eq "the body record is one replies line holding only body_sections" \
  '{"body_sections":[{"heading":"Verification","text":"Ran the suite.\nLeft out: nothing"}]}' "$(jq -c . "$STUB/replies.jsonl")"
run record-body "$STUB/scratch/body.json" >/dev/null 2>&1
assert_exit "a second body record in the round is refused" 1 "$?"
disposition '{"disposition":"INCORRECT","evidence":["src/a.js:3"],"note":"Guarded."}'
run record PRRT_a "$STUB/scratch/d.json" >/dev/null 2>&1
assert_exit "a reply still records beside the body record" 0 "$?"

REPLIES_CAP=49152
filler() {
  jq -nc --arg note "$(printf 'n%.0s' $(seq 1 "$1"))" '{thread:"PRRT_fill",disposition:"UNCERTAIN",evidence:[],fix_sha:"",note:$note}' >>"$STUB/replies.jsonl"
}
setup
jq '.body_sections = [{"heading":"Verification","text":"Old run."}]' "$STUB/threads.json" >"$STUB/t2" && mv "$STUB/t2" "$STUB/threads.json"
filler $((REPLIES_CAP - 200))
body_file "{\"sections\":[{\"heading\":\"Verification\",\"text\":\"$(printf 'v%.0s' {1..300})\"}]}"
run record-body "$STUB/scratch/body.json" >/dev/null 2>&1
assert_exit "record-body refuses a record that would pass the replies cap" 1 "$?"
assert_eq "the refused body record leaves the replies file as it was" 1 "$(recorded)"
setup
jq '.body_sections = [{"heading":"Verification","text":"Old run."}]' "$STUB/threads.json" >"$STUB/t2" && mv "$STUB/t2" "$STUB/threads.json"
body_file "{\"sections\":[{\"heading\":\"Verification\",\"text\":\"$(printf 'v%.0s' {1..3000})\"}]}"
run record-body "$STUB/scratch/body.json" >/dev/null 2>&1
filler $((REPLIES_CAP - $(wc -c <"$STUB/replies.jsonl") - 120))
disposition '{"disposition":"INCORRECT","evidence":["src/a.js:3"],"note":"Guarded at src/a.js:2 before the read."}'
out=$(run record PRRT_a "$STUB/scratch/d.json" 2>&1)
assert_exit "a reply that would pass the cap beside the body record still records" 0 "$?"
assert_eq "the body record yields to the reply" 0 "$(jq -s 'map(select(has("body_sections"))) | length' "$STUB/replies.jsonl")"
assert_eq "the reply is recorded" 1 "$(jq -s 'map(select(.thread == "PRRT_a")) | length' "$STUB/replies.jsonl")"
size=$(wc -c <"$STUB/replies.jsonl")
assert_eq "the replies file stays within the cap" 1 "$((size <= REPLIES_CAP))"
assert_contains "the tool says the body record was dropped" "$out" "body sections were dropped"
setup
filler $((REPLIES_CAP - 120))
disposition '{"disposition":"INCORRECT","evidence":["src/a.js:3"],"note":"Guarded at src/a.js:2 before the read."}'
run record PRRT_a "$STUB/scratch/d.json" >/dev/null 2>&1
assert_exit "a reply that would pass the cap with no body record to yield is refused" 1 "$?"

setup
assert_eq "comments prints [] when the round has no comment item" "[]" "$(run comments | jq -c .)"
jq '.pr_comments = [{"id":"PRC_500","comment_id":500,"author":"kyle-sexton","body":"PR-fix lane: why?"}]' "$STUB/threads.json" >"$STUB/t2" && mv "$STUB/t2" "$STUB/threads.json"
assert_eq "comments prints the round's comment items" "PRC_500" "$(run comments | jq -r 'map(.id) | join(" ")')"
disposition '{"disposition":"answered","evidence":[],"note":"The cache is skipped on a cold start."}'
run record PRC_500 "$STUB/scratch/d.json" >/dev/null 2>&1
assert_exit "record takes answered for a comment item" 0 "$?"
assert_eq "the answer is recorded under the comment item's id" "PRC_500 answered" "$(jq -r '"\(.thread) \(.disposition)"' "$STUB/replies.jsonl")"
setup
jq '.pr_comments = [{"id":"PRC_500","comment_id":500}]' "$STUB/threads.json" >"$STUB/t2" && mv "$STUB/t2" "$STUB/threads.json"
disposition '{"disposition":"VALID","evidence":["src/a.js:3"],"note":"Fixed."}'
run record PRC_500 "$STUB/scratch/d.json" >/dev/null 2>&1
assert_exit "record refuses VALID for a comment item" 1 "$?"
disposition '{"disposition":"answered","evidence":[],"note":"An answer."}'
run record PRC_501 "$STUB/scratch/d.json" >/dev/null 2>&1
assert_exit "record refuses a comment id the round does not hold" 1 "$?"
run record PRRT_a "$STUB/scratch/d.json" >/dev/null 2>&1
assert_exit "record refuses answered for a review thread" 1 "$?"
assert_eq "nothing refused is recorded" 0 "$(recorded)"

[[ $FAILED -eq 0 ]] || exit 1
exit 0
