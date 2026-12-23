#!/usr/bin/env bash
# test-scope: plugins/code-metrics/scripts/collectors/*.py plugins/code-metrics/scripts/fixtures/* plugins/code-metrics/skills/audit/SKILL.md plugins/code-metrics/skills/audit/actions/size.md
# test-scope: plugins/code-metrics/scripts/yaml_subset.py
# test-scope: docs/conventions/ecosystems/*.yaml # runs from the repo root, so the config resolver reads its languages
# test-scope: scripts/cross-plugin-source-registry.txt
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/audit-size.sh"
REPO_ROOT="$SCRIPT_DIR"
while [[ -n "$REPO_ROOT" && ! -f "$REPO_ROOT/.claude-plugin/marketplace.json" ]]; do REPO_ROOT="${REPO_ROOT%/*}"; done
[[ -n "$REPO_ROOT" ]] || {
  echo 'cannot locate repo root (.claude-plugin/marketplace.json)' >&2
  exit 2
}
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
SOURCES="plugins/code-metrics/scripts/fixtures/sources"
cd "$REPO_ROOT" || exit 2

FAILED=0
CASE_NUM=0
# shellcheck source=plugins/code-metrics/scripts/test-helpers.sh
source "$PLUGIN_ROOT/scripts/test-helpers.sh"

unset CODE_METRICS_DISABLE_BUNDLED
REPORTS="$(mktemp -d)" || exit 2
EMPTY_PATH="$(mktemp -d)" || exit 2
NO_PYTHON="$(mktemp -d)" || exit 2
TARGET="$(mktemp -d)" || exit 2
ELSEWHERE="$(mktemp -d)" || exit 2
trap 'rm -rf "$REPORTS" "$EMPTY_PATH" "$NO_PYTHON" "$TARGET" "$ELSEWHERE"' EXIT
export CODE_METRICS_REPORT_DIR="$REPORTS"

out="$(bash "$SCRIPT" --json --all "$SOURCES")"
rc=$?
assert_eq "--json exits 0" 0 "$rc"
assert_doc "--json prints a code-metrics/v3 document for audit-size" "$out" \
  'd["schema"]=="code-metrics/v3" and d["skill"]=="audit-size" and d["run"]'

out="$(bash "$SCRIPT" --all "$SOURCES")"
rc=$?
assert_eq "markdown exits 0" 0 "$rc"
assert_contains "markdown carries the run table" "$out" "## Coverage of this run"
assert_contains "markdown carries the plugin-default reference" "$out" "| file_lines | 1000 |"
assert_contains "markdown lists the python fixture" "$out" "cm_sample.py"

# shellcheck source=plugins/code-metrics/scripts/tool-free-path.sh
source "$PLUGIN_ROOT/scripts/tool-free-path.sh"
cm_assert_tool_free_path "$EMPTY_PATH"
out="$(CODE_METRICS_DISABLE_BUNDLED=1 PATH="$EMPTY_PATH" bash "$SCRIPT" --all "$SOURCES" 2>/dev/null || true)"
assert_contains "all-unavailable run renders the Measured nothing headline" "$out" "Measured nothing"

bash "$SCRIPT" "$SOURCES/does-not-exist.py" >/dev/null 2>&1
assert_eq "a missing explicit path exits 2" 2 "$?"

out="$(bash "$SCRIPT" --json --all --file-lines 10 "$SOURCES")"
assert_eq "--file-lines exits 0" 0 "$?"
assert_doc "--file-lines replaces the reference and names itself as the layer" "$out" \
  'next(t for t in d["thresholds"] if t["measure"]=="file_lines")["reference"]==10 and next(t for t in d["thresholds"] if t["measure"]=="file_lines")["layer"]=="this run (--file-lines)"'
assert_doc "--file-lines counts files against the new reference" "$out" \
  'any("file_lines" in (m.get("over_reference") or []) for m in d["measures"])'
out="$(bash "$SCRIPT" --json --all "$SOURCES")"
assert_doc "without --file-lines no fixture is over the reference" "$out" \
  'not any(m.get("over_reference") for m in d["measures"])'
for bad in 0 -5 12x ""; do
  err="$(bash "$SCRIPT" --all --file-lines "$bad" "$SOURCES" 2>&1 >/dev/null)"
  assert_eq "--file-lines '$bad' exits 2" 2 "$?"
  assert_contains "--file-lines '$bad' names the option" "$err" "--file-lines takes a positive whole number"
done
bash "$SCRIPT" --all "$SOURCES" --file-lines >/dev/null 2>&1
assert_eq "--file-lines with no value exits 2" 2 "$?"

CHURN="$(mktemp -d)" || exit 2
(
  cd "$CHURN" || exit 2
  git init -q && git symbolic-ref HEAD refs/heads/main
  commit() { git -c user.name="$1" -c user.email=t@example.invalid commit -q -m "$2"; }
  seq 1 30 >busy.txt && seq 1 40 >quiet.txt && echo one >short.txt
  git add busy.txt quiet.txt short.txt && commit dev "add"
  echo 31 >>busy.txt && git add busy.txt && commit dev "busy again"
  echo 32 >>busy.txt && git add busy.txt && commit 'release[bot]' "bot touch"
  git mv busy.txt moved.txt && commit dev "move"
)
out="$(cd "$CHURN" && bash "$SCRIPT" --json --all --file-lines 20 --commits-since "10 years ago")"
assert_eq "--commits-since exits 0" 0 "$?"
assert_doc "--commits-since lists only files at or above the reference, most commits first, bots left out, renames followed" "$out" \
  '[(r["file"], r["commits"]) for r in d["file_commits"]["rows"]] == [("moved.txt", 3), ("quiet.txt", 1)]'
out="$(cd "$CHURN" && bash "$SCRIPT" --all --file-lines 20 --commits-since "10 years ago")"
assert_contains "--commits-since renders its table in markdown" "$out" "| moved.txt | 32 | 3 |"
out="$(bash "$SCRIPT" --json --all "$SOURCES")"
assert_doc "no --commits-since, no file_commits key" "$out" '"file_commits" not in d'
bash "$SCRIPT" --all "$SOURCES" --commits-since >/dev/null 2>&1
assert_eq "--commits-since with no value exits 2" 2 "$?"
rm -rf "${CHURN:?}"

GATE="$(mktemp -d)" || exit 2
GATE_HOME="$(mktemp -d)" || exit 2
(
  cd "$GATE" || exit 2
  git init -q && git symbolic-ref HEAD refs/heads/main
  seq 1 3 >small.txt && seq 1 6 >over.txt
  git add small.txt over.txt
  git -c user.name=dev -c user.email=t@example.invalid commit -q -m base
  mkdir -p docs/conventions .claude
)
team() { printf 'scope:\n  exclude: ["docs/**", ".claude/**"]\nsize:\n%s' "$1" >"$GATE/docs/conventions/code-metrics.yaml"; }
gate() { (cd "$GATE" && CODE_METRICS_HOME="$GATE_HOME" bash "$SCRIPT" --base HEAD "$@" 2>&1); }

team $'  file_lines: 5\n  check: crossing\n'
seq 1 6 >"$GATE/small.txt"
out="$(gate --check)"
assert_eq "--check fails a file that crossed the reference (exit 1)" 1 "$?"
assert_contains "--check names the crossing with both counts" "$out" "| small.txt | 3 | 6 | fails: crossed the reference |"
assert_contains "--check says what to do" "$out" "Split each failing file along a real responsibility boundary"
out="$(cd "$GATE" && CODE_METRICS_HOME="$GATE_HOME" bash "$SCRIPT" --json --base HEAD --check 2>/dev/null)"
assert_eq "--json --check keeps the failing exit" 1 "$?"
assert_doc "--json --check carries the size_check block" "$out" \
  'd["size_check"]["rule"]=="crossing" and d["size_check"]["layer"]=="team" and d["size_check"]["failed"]==1'
gate >/dev/null
assert_eq "without --check the crossing only reports (exit 0)" 0 "$?"
out="$(gate --check --all)"
assert_eq "--check over --all cannot decide (exit 2)" 2 "$?"
assert_contains "--check over --all says it needs the change scope" "$out" "needs the change scope"

printf '.claude/\ndocs/conventions/**/*.local.*\n' >"$GATE/.gitignore"
printf 'size:\n  check: report\n' >"$GATE/docs/conventions/code-metrics.local.yaml"
out="$(gate --check)"
assert_eq "a personal override of report wins over the team rule (exit 0)" 0 "$?"
assert_contains "the report names the personal layer" "$out" "\`size.check\` is \`report\` (local)"
rm -f "$GATE/docs/conventions/code-metrics.local.yaml"
printf 'size:\n  check: report\n' >"$GATE/.claude/code-metrics.local.yaml"
out="$(gate --check)"
assert_eq "an old personal file alone is not read (exit 1)" 1 "$?"
rm -f "$GATE/.claude/code-metrics.local.yaml" "$GATE/.gitignore"

team $'  file_lines: 5\n'
user_file="$GATE_HOME/cfg/code-metrics.yaml"
old_user="$GATE_HOME/.claude/code-metrics.yaml"
mkdir -p "$GATE_HOME/cfg" "$GATE_HOME/.claude"
printf 'size:\n  check: crossing\n' >"$user_file"
out="$(gate --check --user-file "$user_file")"
assert_eq "the option's file alone sets the rule (exit 1)" 1 "$?"
assert_contains "the report names the userConfig layer" "$out" "Rule \`crossing\` (userConfig)"
rm -f "$user_file"
printf 'size:\n  check: crossing\n' >"$old_user"
out="$(gate --check)"
assert_eq "an old user-global file alone is not read (exit 0)" 0 "$?"
rm -rf "${GATE_HOME:?}/cfg" "${GATE_HOME:?}/.claude"

team $'  file_lines: 50\n  check: crossing\n'
gate --check >/dev/null
assert_eq "a raised team reference is honored (exit 0)" 0 "$?"
team $'  file_lines: 5\n  check: crossing\n'
gate --check --file-lines 50 >/dev/null
assert_eq "a raised --file-lines reference is honored (exit 0)" 0 "$?"
printf 'scope:\n  exclude: ["docs/**", ".claude/**", "small.txt"]\nsize:\n  file_lines: 5\n  check: crossing\n' >"$GATE/docs/conventions/code-metrics.yaml"
gate --check >/dev/null
assert_eq "an excluded file is not checked (exit 0)" 0 "$?"

team $'  file_lines: 5\n  check: report\n'
gate --check >/dev/null
assert_eq "check off passes whatever the sizes (exit 0)" 0 "$?"

seq 1 3 >"$GATE/small.txt"
seq 1 9 >"$GATE/over.txt"
team $'  file_lines: 5\n  check: crossing\n'
out="$(gate --check)"
assert_eq "an already-over file that grew passes under crossing (exit 0)" 0 "$?"
assert_contains "and is reported" "$out" "| over.txt | 6 | 9 | reported: already over, grew |"
team $'  file_lines: 5\n  check: crossing-or-growth\n'
gate --check >/dev/null
assert_eq "an already-over file that grew fails under crossing-or-growth (exit 1)" 1 "$?"

BROKEN="$(mktemp -d)" || exit 2
cat >"$BROKEN/scc" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "--version" ]]; then printf 'scc version 9.9.9\n'; exit 0; fi
printf 'not json\n'
exit 1
EOF
chmod +x "$BROKEN/scc"
team $'  file_lines: 5\n  check: report\n'
(cd "$GATE" && CODE_METRICS_HOME="$GATE_HOME" PATH="$BROKEN:$PATH" bash "$SCRIPT" --base HEAD --check >/dev/null 2>&1)
assert_eq "--check under report keeps a failed collector's exit 3" 3 "$?"
team $'  file_lines: 5\n  check: crossing\n'
(cd "$GATE" && CODE_METRICS_HOME="$GATE_HOME" PATH="$BROKEN:$PATH" bash "$SCRIPT" --base HEAD --check >/dev/null 2>&1)
assert_eq "--check under a rule cannot decide past a failed collector (exit 2)" 2 "$?"
rm -rf "${BROKEN:?}"

mkdir -p "$GATE/lib" "$GATE/plugins/p/scripts"
printf 'lib/tool.txt -> plugins/*/scripts/tool.txt\n' >"$GATE/docs/registry.txt"
printf 'lib/tool.txt plugins/p/scripts/tool.txt\n' >"$GATE/docs/copies.txt"
printf 'scope:\n  exclude: ["docs/**", ".claude/**"]\n  registries: [docs/registry.txt]\nsize:\n  file_lines: 5\n  check: crossing\n' >"$GATE/docs/conventions/code-metrics.yaml"
seq 1 4 >"$GATE/lib/tool.txt"
seq 1 7 >"$GATE/plugins/p/scripts/tool.txt"
gate --check >/dev/null
assert_eq "a registry line without a copies manifest exempts nothing (exit 1)" 1 "$?"
printf 'scope:\n  exclude: ["docs/**", ".claude/**"]\n  registries: [docs/registry.txt]\nsize:\n  file_lines: 5\n  check: crossing\n  copies_manifest: docs/missing.txt\n' >"$GATE/docs/conventions/code-metrics.yaml"
out="$(gate --check)"
assert_eq "a copies manifest that does not exist exits 2" 2 "$?"
assert_contains "the missing manifest is named" "$out" "size.copies_manifest not found: docs/missing.txt"
printf 'scope:\n  exclude: ["docs/**", ".claude/**"]\n  registries: [docs/registry.txt]\nsize:\n  file_lines: 5\n  check: crossing\n  copies_manifest: docs/copies.txt\n' >"$GATE/docs/conventions/code-metrics.yaml"
out="$(gate --check)"
assert_eq "a copy in the registry and the manifest that crossed passes (exit 0)" 0 "$?"
assert_contains "the copy is reported at its canonical" "$out" "| plugins/p/scripts/tool.txt | 0 | 7 | reported: a copy, measured at its canonical lib/tool.txt |"
mkdir -p "$GATE/plugins/q/scripts"
seq 1 7 >"$GATE/plugins/q/scripts/tool.txt"
out="$(gate --check)"
assert_eq "a copy only the registry glob matches still fails (exit 1)" 1 "$?"
assert_contains "the unlisted copy's crossing is named" "$out" "| plugins/q/scripts/tool.txt | 0 | 7 | fails: crossed the reference |"
rm -rf "${GATE:?}/plugins/q"
seq 1 7 >"$GATE/lib/tool.txt"
out="$(gate --check)"
assert_eq "the canonical that crossed still fails (exit 1)" 1 "$?"
assert_contains "the canonical's crossing is named" "$out" "| lib/tool.txt | 0 | 7 | fails: crossed the reference |"
rm -rf "${GATE:?}/lib" "${GATE:?}/plugins"

team $'  file_lines: 5\n  check: true\n'
out="$(gate --check)"
assert_eq "an invalid size.check exits 2" 2 "$?"
assert_contains "the invalid value is named" "$out" "size.check must be report, crossing or crossing-or-growth"
rm -rf "${GATE:?}" "${GATE_HOME:?}"

for tree in "$TARGET" "$ELSEWHERE"; do
  (
    cd "$tree" || exit 2
    git init -q && git symbolic-ref HEAD refs/heads/main
    seq 1 3 >small.txt && git add small.txt
    git -c user.name=dev -c user.email=t@example.invalid commit -q -m base
  )
done
mkdir -p "$TARGET/docs/conventions"
printf 'scope:\n  exclude: ["docs/**"]\nsize:\n  file_lines: 5\n  check: crossing\n' >"$TARGET/docs/conventions/code-metrics.yaml"
seq 1 7 >"$TARGET/big.txt"
target_top="$(cd "$TARGET" && pwd -P)"
outside() { (cd "$ELSEWHERE" && CODE_METRICS_HOME="$ELSEWHERE" bash "$SCRIPT" "$@"); }
out="$(outside --base HEAD --check 2>&1)"
assert_eq "--check with no --repo measures the working directory's repository (exit 0)" 0 "$?"
assert_contains "where nothing changed" "$out" "0 file(s)"
out="$(outside --repo "$TARGET" --base HEAD --check 2>&1)"
assert_eq "--check --repo from outside the target fails its crossing file (exit 1)" 1 "$?"
assert_contains "and names the target's file" "$out" "| big.txt | 0 | 7 | fails: crossed the reference |"
out="$(outside --json "$TARGET/big.txt" 2>/dev/null)"
assert_eq "a path in another repository exits 0" 0 "$?"
assert_doc "a path in another repository anchors the report at that repository" "$out" \
  "d['root']['path']=='$target_top' and [m['file'] for m in d['measures']]==['big.txt']"
assert_doc "and reads that repository's reference" "$out" \
  'next(t for t in d["thresholds"] if t["measure"]=="file_lines")["reference"]==5'
out="$(outside --json small.txt "$TARGET/big.txt" 2>/dev/null)"
assert_doc "paths across two repositories stay anchored at the working directory's" "$out" \
  "d['root']['path']!='$target_top' and 'small.txt' in [m['file'] for m in d['measures']]"
printf 'small.txt\n' >"$ELSEWHERE/mixed-scope.txt"
out="$(outside --json --scope-file mixed-scope.txt "$TARGET/big.txt" 2>/dev/null)"
assert_eq "a caller-relative scope-file entry beside a path in another repository exits 0" 0 "$?"
assert_doc "and stays anchored at the working directory's repository, measuring its own small.txt" "$out" \
  "d['root']['path']!='$target_top' and 'small.txt' in [m['file'] for m in d['measures']] and len(d['measures'])==2"
printf '%s\n' "$TARGET/small.txt" >"$ELSEWHERE/target-scope.txt"
out="$(outside --json --scope-file target-scope.txt "$TARGET/big.txt" 2>/dev/null)"
assert_doc "scope-file entries and paths all in another repository anchor the report there" "$out" \
  "d['root']['path']=='$target_top' and sorted(m['file'] for m in d['measures'])==['big.txt', 'small.txt']"

grep -q 'audit-size.sh \[--json\]' < <(bash "$SCRIPT" --help 2>&1)
assert_eq "--help prints usage" 0 "$?"
grep -q 'audit-size.sh \[--json\].* \[--check\] ' < <(bash "$SCRIPT" --help 2>&1)
assert_eq "--help lists --check on the usage line" 0 "$?"
assert_contains "--help states the --check exit codes" "$(bash "$SCRIPT" --help 2>&1)" \
  "Under \`--check\`, 1 means a changed file failed the rule, and 2"

for name in python3 python py; do
  printf '#!/usr/bin/env bash\nexit 1\n' >"$NO_PYTHON/$name"
  chmod +x "$NO_PYTHON/$name"
done
floor="$(sed -n 's/^MIN_PYTHON = (\([0-9]*\), \([0-9]*\)).*/\1.\2/p' "$PLUGIN_ROOT/scripts/report.py")"
err="$(PATH="$NO_PYTHON:$PATH" bash "$SCRIPT" --all "$SOURCES" 2>&1 >/dev/null)"
rc=$?
assert_eq "no Python exits 2" 2 "$rc"
assert_eq "no Python prints the prerequisite line" \
  "audit-size.sh: Python ${floor}+ not found (tried python3, python, py -3); it is a required prerequisite" "$err"

provenance="$("$PY" -c '
import json, sys
doc = json.load(open(sys.argv[1]))
print(next(t["provenance"] for t in doc["thresholds"] if t["measure"] == "file_lines"))
' "$PLUGIN_ROOT/scripts/config-defaults.json")"
for surface in "$SCRIPT_DIR/../actions/size.md" "$SCRIPT_DIR/../../principles/reference/thresholds.md"; do
  folded="$(tr -s '[:space:]' ' ' <"$surface")"
  case "$folded" in
    *"$provenance"*) pass "${surface##*/} carries the file_lines provenance verbatim" ;;
    *) fail "${surface##*/} carries the file_lines provenance verbatim" "$provenance" "$(printf '%s' "$folded" | grep -o '.\{0,80\}ISO-backed.\{0,80\}' | head -1)" ;;
  esac
done

description="$(sed -n '2p' "$SCRIPT_DIR/../SKILL.md")"
case "$description" in
  *"wrong tool"*) fail "the description no longer disowns --all" "no 'wrong tool' clause" "$description" ;;
  *"(\`--all\`)"*) pass "the description no longer disowns --all" ;;
  *) fail "the description no longer disowns --all" "names --all" "$description" ;;
esac
length="$("$PY" -c 'import sys; print(len(sys.argv[1]))' "$description")"
if [[ "$length" -lt 1024 ]]; then pass "the description is under 1024 codepoints ($length)"; else fail "the description is under 1024 codepoints" "< 1024" "$length"; fi

printf '%d cases, %d failed\n' "$CASE_NUM" "$FAILED"
exit $((FAILED > 0 ? 1 : 0))
