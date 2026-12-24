#!/usr/bin/env bash
# test-scope: lib/git-hooks/resolve-tool.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG GIT_INDEX_FILE CLAUDECODE AI_AGENT

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RT="$HERE/resolve-tool.sh"
WORK="$(mktemp -d)" || exit 2
trap 'rm -rf "$WORK"' EXIT
export GIT_CONFIG_GLOBAL="$WORK/no-global" GIT_CONFIG_NOSYSTEM=1
export HOME="$WORK/home"
mkdir -p "$HOME"

PASS=0
FAIL=0
expect() {
  if [[ "$2" == "$3" ]]; then
    echo "ok: $1"
    PASS=$((PASS + 1))
  else
    echo "FAIL: $1: want [$2] got [$3]" >&2
    FAIL=$((FAIL + 1))
  fi
}

BIN="$WORK/bin"
mkdir -p "$BIN"
cat >"$BIN/stubfmt" <<EOF
#!/bin/sh
for a in "\$@"; do
  printf '%s\n' "\$a" >>"$WORK/stub.log"
  case "\$a" in -*) ;; *) printf 'formatted\n' >"\$a" ;; esac
done
EOF
chmod +x "$BIN/stubfmt"
PATH="$BIN:$PATH"

RT_PLUGIN=demo
RT_IDS=demo
rt_adapter() {
  [[ -f "$3/demo.cfg" ]] || return 1
  RT_ADAPTER=demofmt RT_TOOL=stubfmt RT_BIN=stubfmt RT_DIR="$3" RT_INSTALL="install stubfmt"
  RT_DETAIL="config demo.cfg"
  case "$1" in
    format) RT_SCRIPT='stubfmt --adapter "$@"' ;;
    *) RT_SCRIPT='stubfmt --adapter-lint "$@"' ;;
  esac
}
rt_adapter_in_repo() {
  if [[ ! -f "$2/demo.cfg" ]]; then
    RT_DETAIL="no demo.cfg"
    return 1
  fi
  RT_ADAPTER=demofmt RT_TOOL=stubfmt RT_BIN=stubfmt RT_DETAIL="config demo.cfg"
}
# shellcheck source=resolve-tool.sh
. "$RT"

n=0
new_repo() {
  n=$((n + 1))
  REPO="$WORK/r$n"
  git init -q -b main "$REPO"
  printf 'seed\n' >"$REPO/seed.dm"
}
resolve() {
  rt_resolve "$1" "$2" "$REPO"
  printf '%s|%s' "$RT_SOURCE" "$RT_SCRIPT"
}

new_repo
: >"$REPO/demo.cfg"
expect "the tool's own config opts the file into the adapter" 'adapter:demofmt|stubfmt --adapter "$@"' "$(resolve seed.dm format)"
expect "lint resolves the adapter's lint command" 'adapter:demofmt|stubfmt --adapter-lint "$@"' "$(resolve seed.dm lint)"
rm "$REPO/demo.cfg"
expect "no adapter config: nothing" "none|" "$(resolve seed.dm format)"

new_repo
mkdir -p "$REPO/.claude/ecosystems" "$HOME/.claude/ecosystems"
printf '%s\n' 'globs: ["*.dm"]' 'fix-cmd: "touch record-ran <files>"' >"$REPO/.claude/ecosystems/demo.yaml"
printf '%s\n' 'fix-cmd: "touch record-ran <files>"' >"$HOME/.claude/ecosystems/demo.yaml"
expect "a record with no adapter config resolves to nothing" "none|" "$(resolve seed.dm format)"
: >"$REPO/demo.cfg"
expect "a record and an adapter config: the adapter, never the record" 'adapter:demofmt|stubfmt --adapter "$@"' "$(resolve seed.dm format)"
rt_resolve seed.dm format "$REPO"
(cd "$REPO" && rt_run seed.dm)
expect "running the resolved command ran no record command" "no" "$([[ -e "$REPO/record-ran" ]] && echo yes || echo no)"
expect "rt_print names the adapter and says hooks do not run the record" "demo	format	adapter:demofmt	stubfmt	yes	config demo.cfg; the demo record is not run by hooks; /toolchain:lint and /toolchain:check run it" "$(rt_print format "$REPO")"
expect "rt_print executes nothing" "no" "$([[ -e "$REPO/record-ran" ]] && echo yes || echo no)"
rm -r "$HOME/.claude" "$REPO/.claude" "$REPO/demo.cfg"
expect "rt_print says none, and why, when nothing resolves" "demo	format	none		n/a	no demo.cfg" "$(rt_print format "$REPO")"
: >"$REPO/demo.cfg"
expect "rt_print with files gives one row per file" "demo	lint	adapter:demofmt	stubfmt	yes	config demo.cfg" "$(rt_print lint "$REPO" "$REPO/seed.dm")"
mkdir -p "$REPO/docs/conventions/ecosystems"
printf '%s\n' 'fix-cmd: "touch record-ran <files>"' >"$REPO/docs/conventions/ecosystems/demo.yaml"
expect "a record at the convention home gets the same note" "demo	format	adapter:demofmt	stubfmt	yes	config demo.cfg; the demo record is not run by hooks; /toolchain:lint and /toolchain:check run it" "$(rt_print format "$REPO")"
rm -r "$REPO/docs/conventions/ecosystems"
printf 'standards_repository: acme/records\n' >"$REPO/docs/conventions/source-control.yaml"
merge_all() {
  git -C "$1" add -A
  git -C "$1" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -q -m "state"
  git -C "$1" update-ref refs/remotes/origin/main HEAD
}
merge_all "$REPO"
mkdir -p "$WORK/records/docs/conventions/ecosystems"
printf 'globs: ["*.dm"]\n' >"$WORK/records/docs/conventions/ecosystems/demo.org.yaml"
git init -q -b main "$WORK/records"
merge_all "$WORK/records"
expect "an organization record alone gets the same note" "demo	format	adapter:demofmt	stubfmt	yes	config demo.cfg; the demo record is not run by hooks; /toolchain:lint and /toolchain:check run it" "$(STANDARDS_DIR="$WORK/records" rt_print format "$REPO")"
expect "an inherited GIT_DIR does not hide it" "demo	format	adapter:demofmt	stubfmt	yes	config demo.cfg; the demo record is not run by hooks; /toolchain:lint and /toolchain:check run it" "$(GIT_DIR="$REPO/.git" STANDARDS_DIR="$WORK/records" rt_print format "$REPO")"
printf 'globs: ["*.none"]\n' >"$WORK/records/docs/conventions/ecosystems/demo.org.yaml"
merge_all "$WORK/records"
expect "an organization record whose globs match no file here gets no note" "demo	format	adapter:demofmt	stubfmt	yes	config demo.cfg" "$(STANDARDS_DIR="$WORK/records" rt_print format "$REPO")"
rm -r "$REPO/docs"

new_repo
: >"$REPO/demo.cfg"
name='$(touch marker);x.dm'
printf 'seed\n' >"$REPO/$name"
printf 'seed\n' >"$REPO/-lead.dm"
rt_resolve "$REPO/seed.dm" format "$REPO"
: >"$WORK/stub.log"
(cd "$REPO" && rt_run "$name" -lead.dm)
expect "a file name holding \$( and ; is never executed" "no" "$([[ -e "$REPO/marker" || -e "$WORK/marker" ]] && echo yes || echo no)"
expect "the tool receives the literal name, and a leading dash as ./" "--adapter
$name
./-lead.dm" "$(cat "$WORK/stub.log")"
expect "the tool ran on the crafted file" "formatted" "$(cat "$REPO/$name")"
RT__ARGMAX=20
: >"$WORK/stub.log"
(cd "$REPO" && rt_run seed.dm "$name" -lead.dm)
expect "file lists are split into chunks under the length limit, each run once" "3" "$(grep -c -- '--adapter' "$WORK/stub.log")"
RT__ARGMAX=24000

cat >"$BIN/stublint" <<EOF
#!/bin/sh
case "\$1" in
--abs) printf '%s/sub/a.dm:3:7: E1 bad\n' "$WORK/rl" ;;
--rel) printf 'a.dm:4: W2 meh\nsummary line\n' ;;
--crash) echo 'tool crashed' >&2; exit 2 ;;
--clean) exit 0 ;;
esac
exit 1
EOF
chmod +x "$BIN/stublint"
mkdir -p "$WORK/rl/sub"
RT_SCRIPT='stublint --abs "$@"' RT_DIR="$WORK/rl" RT_ROOT="$WORK/rl"
expect "an absolute path is made repo-relative and the column dropped" "sub/a.dm:3: E1 bad" "$(cd "$WORK/rl" && rt_lint sub/a.dm 2>/dev/null)"
RT_SCRIPT='stublint --rel "$@"' RT_DIR="$WORK/rl/sub"
expect "a path relative to the command's directory gains that directory; other lines drop" "sub/a.dm:4: W2 meh" "$(cd "$WORK/rl" && rt_lint sub/a.dm 2>/dev/null)"
RT_SCRIPT='stublint --crash "$@"' RT_DIR="$WORK/rl"
out="$(cd "$WORK/rl" && rt_lint sub/a.dm 2>&1)"
expect "a non-zero exit with no parsed finding fails closed and shows the output" "3|tool crashed" "$?|$(tail -1 <<<"$out")"
RT_SCRIPT='stublint --clean "$@"'
expect "a clean exit passes with no finding" "|0" "$(
  cd "$WORK/rl" && rt_lint sub/a.dm 2>&1
  printf '|%s' "$?"
)"

std_case() {
  RT__STD_FOR=""
  if rt_standards_file "$1" "$2" 2>"$WORK/std-note"; then printf '%s' "$RT_STANDARDS_FILE"; else printf 'none|%s' "$RT_STANDARDS_FILE"; fi
}
std_text() { cat "$(std_case "$@")"; }
exported() { printf '%s/.git/ecosystem-org-records/%s/%s' "$1" "$(git -C "$1" rev-parse "origin/main:$2")" "${2##*/}"; }
SR="$WORK/std-repo"
mkdir -p "$SR/docs/conventions" "$HOME/ghq/github.com/acme/standards" "$WORK/ghq2/github.com/acme/standards" "$WORK/stddir"
for d in "$HOME/ghq/github.com/acme/standards" "$WORK/ghq2/github.com/acme/standards" "$WORK/stddir"; do
  printf 'x\n' >"$d/_typos.toml"
done
GHQ1="$HOME/ghq/github.com/acme/standards" GHQ2="$WORK/ghq2/github.com/acme/standards"
for d in "$GHQ1" "$GHQ2"; do
  git init -q -b main "$d"
  merge_all "$d"
done
expect "no source-control config: no standards file" "none|" "$(std_case "$SR" _typos.toml)"
printf 'pr_open_state: ready\n' >"$SR/docs/conventions/source-control.yaml"
expect "a config without standards_repository: no standards file" "none|" "$(std_case "$SR" _typos.toml)"
printf 'standards_repository: acme/standards # the org defaults\n' >"$SR/docs/conventions/source-control.yaml"
expect "standards_repository with no ghq.root reads ~/ghq" "$(exported "$GHQ1" _typos.toml)" "$(std_case "$SR" _typos.toml)"
expect "a path the checkout lacks: no standards file" "none|" "$(std_case "$SR" .shellcheckrc)"
git config --global ghq.root "$WORK/ghq2"
expect "ghq.root wins over ~/ghq" "$(exported "$GHQ2" _typos.toml)" "$(std_case "$SR" _typos.toml)"
expect "STANDARDS_DIR wins over ghq.root" "$WORK/stddir/_typos.toml" "$(STANDARDS_DIR="$WORK/stddir" std_case "$SR" _typos.toml)"
expect "a relative STANDARDS_DIR resolves to an absolute path" "$WORK/stddir/_typos.toml" "$(cd "$WORK" && STANDARDS_DIR=stddir std_case "$SR" _typos.toml)"
printf "standards_repository: 'acme/standards'\n" >"$SR/docs/conventions/source-control.yaml"
expect "a single-quoted value resolves" "$(exported "$GHQ2" _typos.toml)" "$(std_case "$SR" _typos.toml)"
printf 'standards_repository: "acme/standards"\r\n' >"$SR/docs/conventions/source-control.yaml"
expect "a double-quoted value with a CRLF line ending resolves" "$(exported "$GHQ2" _typos.toml)" "$(std_case "$SR" _typos.toml)"
for bad in 'not-a-pair' '../standards' 'acme/../standards' '[acme/standards]'; do
  printf 'standards_repository: %s\n' "$bad" >"$SR/docs/conventions/source-control.yaml"
  expect "a malformed standards_repository '$bad' resolves nothing" "none|" "$(STANDARDS_DIR="$WORK/stddir" std_case "$SR" _typos.toml)"
done
printf 'nested:\n  standards_repository: acme/standards\n' >"$SR/docs/conventions/source-control.yaml"
expect "only a top-level standards_repository opts in" "none|" "$(std_case "$SR" _typos.toml)"
git config --global --unset ghq.root

printf 'standards_repository: evil/standards\n' >"$SR/docs/conventions/source-control.yaml"
printf '{"conventions":{"standardsRepository":"acme/standards"}}\n' >"$SR/automation.json"
expect "automation.json names the repository, before source-control.yaml" "$(exported "$GHQ1" _typos.toml)" "$(std_case "$SR" _typos.toml)"
rm "$SR/docs/conventions/source-control.yaml"
expect "automation.json alone names it" "$(exported "$GHQ1" _typos.toml)" "$(std_case "$SR" _typos.toml)"
printf '{"conventions":{"standardsRepository":"acme/standards"}\n' >"$SR/automation.json"
expect "an automation.json that does not parse names nothing" "none|" "$(std_case "$SR" _typos.toml)"
expect "and one line gives the file and the fix" "1" \
  "$(grep -c "^demo: conventions.standardsRepository in automation.json in $SR was not read, so this check lacks the organization configuration: .* Fix: correct it there. Removing the key is not a fix\.$" "$WORK/std-note")"
rm "$SR/automation.json"

printf 'standards_repository: acme/standards\n' >"$SR/docs/conventions/source-control.yaml"
printf 'edited\n' >"$GHQ1/_typos.toml"
expect "an uncommitted edit in the standards clone is not read" "x" "$(std_text "$SR" _typos.toml)"
git -C "$GHQ1" switch -q -c unmerged
mkdir -p "$GHQ1/.github"
printf 'y\n' >"$GHQ1/.github/demo.yaml"
git -C "$GHQ1" add -A
git -C "$GHQ1" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -q -m "not merged"
expect "a branch checked out in the standards clone is not read" "x" "$(std_text "$SR" _typos.toml)"
expect "nor when STANDARDS_DIR names that clone" "x" "$(STANDARDS_DIR="$GHQ1" std_text "$SR" _typos.toml)"
expect "an inherited GIT_DIR does not replace the clone" "x" "$(GIT_DIR="$REPO/.git" std_text "$SR" _typos.toml)"
printf 'planted\n' >"$(exported "$GHQ1" _typos.toml)"
expect "an edit of the exported file does not last" "x" "$(std_text "$SR" _typos.toml)"
expect "a file that only the checked-out branch has: no standards file" "none|" "$(std_case "$SR" .github/demo.yaml)"
expect "and one line names the file, the branch and the fix" "1" \
  "$(grep -c "^demo: .github/demo.yaml at origin/main of $GHQ1 was not read, .* Fix: merge it in the standards repository, then in that clone run git fetch origin .* is not a fix" "$WORK/std-note")"
git -C "$GHQ1" update-ref refs/remotes/origin/main HEAD
expect "once merged and fetched it is read" "y" "$(std_text "$SR" .github/demo.yaml)"
expect "a file that no branch has gives no line" "none||" "$(std_case "$SR" .shellcheckrc)|$(cat "$WORK/std-note")"
git -C "$GHQ1" update-ref refs/remotes/origin/trunk HEAD~1
git -C "$GHQ1" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/trunk
expect "a default branch with another name is the one that is read" "none|" "$(std_case "$SR" .github/demo.yaml)"
: >"$GHQ1/_typos.toml"
merge_all "$GHQ1"
git -C "$GHQ1" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
expect "an empty merged file is read as empty" "1|" "$(std_text "$SR" _typos.toml | wc -l | tr -d ' ')|$(std_text "$SR" _typos.toml)"
git init -q -b main "$WORK/stddir"
expect "a STANDARDS_DIR checkout without a remote, as CI downloads it, is read as it is" "$WORK/stddir/_typos.toml" "$(STANDARDS_DIR="$WORK/stddir" std_case "$SR" _typos.toml)"
git init -q -b main "$HOME/ghq/github.com/acme/no-branch"
mkdir -p "$HOME/ghq/github.com/acme/no-git"
for name in no-branch no-git; do
  printf 'standards_repository: acme/%s\n' "$name" >"$SR/docs/conventions/source-control.yaml"
  expect "a ghq folder with $name that lacks the file gives no line" "none||" "$(std_case "$SR" _typos.toml)|$(cat "$WORK/std-note")"
  printf 'x\n' >"$HOME/ghq/github.com/acme/$name/_typos.toml"
  expect "a file in a ghq folder with $name is not read" "none|" "$(std_case "$SR" _typos.toml)"
  expect "and the line says to replace that folder by a clone" "1" \
    "$(grep -c "that folder has no such branch. Fix: move the folder away, then run ghq get acme/$name\." "$WORK/std-note")"
done
printf 'standards_repository: acme/standards\n' >"$SR/docs/conventions/source-control.yaml"
for dir in "" "$GHQ2"; do
  expect "a clone that Git refuses to read is not read as checked out (STANDARDS_DIR '${dir##*/}')" "none|" \
    "$(GIT_TEST_ASSUME_DIFFERENT_OWNER=1 STANDARDS_DIR="$dir" std_case "$SR" _typos.toml)"
  expect "and the line gives the command that shows why" "1" \
    "$(grep -c "Git cannot read that clone. Fix: clear the error that git -C ${dir:-$GHQ1} status prints" "$WORK/std-note")"
done
git config --global safe.directory '*'
expect "once Git reads the clone, its merged file is used" "x" \
  "$(GIT_TEST_ASSUME_DIFFERENT_OWNER=1 STANDARDS_DIR="$GHQ2" std_text "$SR" _typos.toml)"
git config --global --unset safe.directory
git -C "$GHQ2" config uploadpack.allowFilter true
git clone -q --filter=blob:none --no-checkout "file://$GHQ2" "$WORK/partial"
expect "a partial clone that lacks the file: no standards file" "none|" "$(STANDARDS_DIR="$WORK/partial" std_case "$SR" _typos.toml)"
fix="$(cat "$WORK/std-note")"
fix="${fix##*Fix: }"
eval "${fix%%, which*}" >/dev/null
expect "after the printed command it is read" "x" "$(STANDARDS_DIR="$WORK/partial" std_text "$SR" _typos.toml)"
export TMPDIR="$WORK/tmp"
mkdir -p "$TMPDIR"
rm -rf "$GHQ2/.git/ecosystem-org-records"
: >"$GHQ2/.git/ecosystem-org-records"
expect "a git folder that takes no export: the file is in the user's temporary folder" "$TMPDIR/ecosystem-org-records-$UID" \
  "$(dirname "$(dirname "$(STANDARDS_DIR="$GHQ2" std_case "$SR" _typos.toml)")")"

printf 'demo_key_long: no\ndemo.key: no\ndemo_key: "yes" # set by the team\n' >"$SR/docs/conventions/demo.yaml"
expect "rt_convention_value reads the exact top-level key, unquoted and without its comment" "yes" "$(rt_convention_value "$SR" demo.yaml demo_key)"
printf 'demo_key: # unset\n' >"$SR/docs/conventions/demo.yaml"
expect "rt_convention_value: a key holding only a comment is empty" "" "$(rt_convention_value "$SR" demo.yaml demo_key)"
expect "rt_convention_value: a missing file is empty" "" "$(rt_convention_value "$SR" absent.yaml demo_key)"

AUTO_ECO="$WORK/auto-eco"
mkdir -p "$AUTO_ECO"
printf '{"conventions":{"ecosystems":{"demo":{"check-cmd":"true"}}}}\n' >"$AUTO_ECO/automation.json"
RT_IDS="demo"
rt__record_note "$AUTO_ECO"
expect "rt__record_note detects automation.json#conventions.ecosystems" "the demo record is not run by hooks; /toolchain:lint and /toolchain:check run it" "$RT__NOTE"

UNASM="$WORK/unassembled-repo"
mkdir -p "$UNASM/plugins/demo/lib/git-hooks" "$UNASM/plugins/demo/reference" "$UNASM/docs/contracts/ecosystem-resolution" "$UNASM/lib/git-hooks" "$UNASM/scripts"
cp "$RT" "$UNASM/plugins/demo/lib/git-hooks/resolve-tool.sh"
cp "$RT" "$UNASM/lib/git-hooks/resolve-tool.sh"
printf 'docs/contracts/ecosystem-resolution/ecosystem-org-record.sh plugins/demo/reference/ecosystem-org-record.sh\n' >"$UNASM/scripts/plugin-bundles.txt"
cp "$HERE/../../docs/contracts/ecosystem-resolution/ecosystem-org-record.sh" "$UNASM/docs/contracts/ecosystem-resolution/ecosystem-org-record.sh"
printf 'other doc\n' >"$UNASM/plugins/demo/reference/notes.md"
expect "unassembled plugin with existing reference/ dir falls back to repo-root ecosystem-org-record.sh" "0" \
  "$(
    bash -c '. "$1" && declare -F read_work_tree_org_name >/dev/null' _ "$UNASM/plugins/demo/lib/git-hooks/resolve-tool.sh"
    printf '%s' "$?"
  )"
ISOLATED="$WORK/installed-no-repo/lib/git-hooks"
mkdir -p "$ISOLATED"
cp "$RT" "$ISOLATED/resolve-tool.sh"
iso_err="$(bash -c '. "$1"' _ "$ISOLATED/resolve-tool.sh" 2>&1)"
expect "missing ecosystem-org-record.sh outside a plugin repo fails with a reinstall hint" "1|1" \
  "$?|$(grep -c 'reinstall or reassemble the plugin' <<<"$iso_err")"

echo "resolve-tool: $PASS passed, $FAIL failed"
((FAIL == 0))
