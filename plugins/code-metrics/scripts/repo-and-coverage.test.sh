#!/usr/bin/env bash
# test-scope: plugins/code-metrics/scripts/dispatch.sh plugins/code-metrics/scripts/entry-common.sh plugins/code-metrics/scripts/pathglob.py plugins/code-metrics/scripts/scope-filter.py plugins/code-metrics/scripts/detect-languages.sh plugins/code-metrics/skills/audit/scripts/audit-size.sh plugins/code-metrics/skills/audit/scripts/audit-complexity.sh plugins/code-metrics/skills/audit/scripts/audit-type-debt.sh plugins/code-metrics/skills/audit-duplication/scripts/audit-duplication.sh plugins/code-metrics/skills/audit-coverage/scripts/audit-coverage.sh
# test-scope: plugins/code-metrics/scripts/collectors/*.py plugins/code-metrics/scripts/yaml_subset.py
set -o pipefail

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "${BASH_SOURCE[0]%/*}" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
CASE_NUM=0
FAILED=0
# shellcheck source=test-helpers.sh
source "$SCRIPT_DIR/test-helpers.sh"

commit_repo() {
  (
    cd "$1" &&
      git init -q &&
      git config user.email test@example.com &&
      git config user.name test &&
      git add -A &&
      git commit --no-gpg-sign -qm init
  )
}
print_scope() {
  local dir="$1"
  shift
  (cd "$dir" && CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" bash "$PLUGIN_ROOT/scripts/dispatch.sh" audit-size --measures file_lines --print-scope "$@" 2>/dev/null)
}

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

REPO="$TMP/sample-repo"
mkdir -p "$REPO/src"
cat >"$REPO/src/app.py" <<'EOF'
def add(a: int, b: int) -> int:
    return a + b
EOF
commit_repo "$REPO"

STUBS="$TMP/stubs"
mkdir -p "$STUBS"
MARKER="$TMP/lizard-ran"
cat >"$STUBS/lizard" <<EOF
#!/usr/bin/env bash
if [[ "\${1:-}" == "--version" ]]; then
  echo "lizard 1.24.0"
  exit 0
fi
touch "$MARKER"
exit 0
EOF
chmod +x "$STUBS/lizard"

OUTSIDE="$TMP/outside"
mkdir -p "$OUTSIDE"

cov_out="$(cd "$REPO" && PATH="$STUBS:$PATH" CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" bash "$PLUGIN_ROOT/skills/audit-coverage/scripts/audit-coverage.sh" --json --all 2>/dev/null)"
cov_rc=$?
assert_eq "empty coverage short-circuits with exit 0" 0 "$cov_rc"
assert_eq "empty coverage skips lizard complexity collector" 0 "$([[ -e "$MARKER" ]] && echo 1 || echo 0)"
cov_status="$(printf '%s' "$cov_out" | "$PY" -c 'import json,sys; print(json.load(sys.stdin)["status"])')"
assert_eq "empty coverage reports status empty" "empty" "$cov_status"

for pair in \
  "audit-size:$PLUGIN_ROOT/skills/audit/scripts/audit-size.sh" \
  "audit-complexity:$PLUGIN_ROOT/skills/audit/scripts/audit-complexity.sh" \
  "audit-type-debt:$PLUGIN_ROOT/skills/audit/scripts/audit-type-debt.sh" \
  "audit-duplication:$PLUGIN_ROOT/skills/audit-duplication/scripts/audit-duplication.sh" \
  "audit-coverage:$PLUGIN_ROOT/skills/audit-coverage/scripts/audit-coverage.sh"; do
  label="${pair%%:*}"
  script="${pair#*:}"
  in_doc="$(cd "$REPO" && CODE_METRICS_HOME="$TMP" CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" bash "$script" --json --all 2>/dev/null)"
  in_rc=$?
  out_doc="$(cd "$OUTSIDE" && CODE_METRICS_HOME="$TMP" CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" bash "$script" --repo "$REPO" --json --all 2>/dev/null)"
  out_rc=$?
  assert_eq "$label --repo exits same as in-repo" "$in_rc" "$out_rc"
  match="$(printf '%s\n\x1e%s' "$in_doc" "$out_doc" | "$PY" -c '
import json, sys
a, b = (json.loads(p) for p in sys.stdin.read().split("\x1e"))
ok = (
    a.get("skill") == b.get("skill")
    and a.get("root") == b.get("root")
    and a.get("status") == b.get("status")
    and a.get("measures") == b.get("measures")
)
print("same" if ok else "diff")
')"
  assert_eq "$label --repo matches in-repo JSON" "same" "$match"
done

bad_rc=0
(cd "$OUTSIDE" && CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" bash "$PLUGIN_ROOT/skills/audit/scripts/audit-size.sh" --repo "$TMP/no-such-dir" --json --all >/dev/null 2>&1) || bad_rc=$?
assert_eq "non-existent --repo exits 2" 2 "$bad_rc"

CLEAN_REPO="$TMP/clean-nul-repo"
mkdir -p "$CLEAN_REPO/src"
printf 'x = 1\n' >"$CLEAN_REPO/src/ok.py"
"$PY" -c 'open(r"'"$CLEAN_REPO"'/src/nul.py", "wb").write(b"a = 1\x00\n")'
"$PY" -c 'open(r"'"$CLEAN_REPO"'/src/utf16.ps1", "wb").write("Write-Host hi\n".encode("utf-16"))'
commit_repo "$CLEAN_REPO"
nul_scope="$(print_scope "$CLEAN_REPO" --all)"
assert_eq "clean repo --all drops committed NUL .py and UTF-16 .ps1" $'python\tsrc/ok.py' "$nul_scope"
sub_nul_scope="$(print_scope "$CLEAN_REPO/src" --all)"
assert_eq "clean repo subdirectory --all drops committed NUL .py and UTF-16 .ps1" $'python\tok.py' "$sub_nul_scope"

# shellcheck source=entry-common.sh
source "$PLUGIN_ROOT/scripts/entry-common.sh"
assert_eq "cm_abs_path preserves Windows forward-slash drive path" "C:/repo/config.json" "$(cm_abs_path "C:/repo/config.json")"
assert_eq "cm_abs_path preserves Windows backslash drive path" 'C:\repo\config.json' "$(cm_abs_path 'C:\repo\config.json')"
newline_parent="$(cd "$REPO" && cm_repo_from_paths "" "$TMP" $'\n/y' && printf '%s|%s' "${CM_REPO-unset}" "${CM_NORMALIZED_ARGS[0]}")"
assert_eq "a path under a newline-only parent stays as typed in the current repository" $'unset|\n/y' "$newline_parent"

printf 'src/app.py\n' >"$OUTSIDE/scope.txt"
cp "$PLUGIN_ROOT/scripts/collector-ladder.tsv" "$OUTSIDE/ladder.tsv"
rel_fwd_doc="$(cd "$OUTSIDE" && CODE_METRICS_HOME="$TMP" CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" bash "$PLUGIN_ROOT/skills/audit/scripts/audit-size.sh" --repo "$REPO" --scope-file scope.txt --ladder ladder.tsv --json 2>/dev/null)"
rel_fwd_rc=$?
assert_eq "audit-size --repo preserves caller-relative --scope-file and --ladder" 0 "$rel_fwd_rc"
rel_fwd_files="$(printf '%s' "$rel_fwd_doc" | "$PY" -c 'import json,sys; print(json.load(sys.stdin)["scope"]["files"])')"
assert_eq "audit-size --repo with caller-relative --scope-file measures 1 file" 1 "$rel_fwd_files"

EXCL_REPO="$TMP/excl-dotdot-repo"
mkdir -p "$EXCL_REPO/src" "$EXCL_REPO/generated" "$EXCL_REPO/docs/conventions"
printf 'x = 1\n' >"$EXCL_REPO/src/ok.py"
printf 'y = 2\n' >"$EXCL_REPO/generated/a.py"
cat >"$EXCL_REPO/docs/conventions/code-metrics.yaml" <<'EOF'
scope:
  exclude:
    - "generated/**"
EOF
commit_repo "$EXCL_REPO"
excl_scope="$(CODE_METRICS_HOME="$TMP" print_scope "$EXCL_REPO" src/../generated/a.py src/ok.py)"
assert_eq "root exclusion normalizes src/../generated/a.py" $'python\tsrc/ok.py' "$excl_scope"

ENC_REPO="$TMP/utf16-attr-repo"
mkdir -p "$ENC_REPO/src"
printf '*.ps1 text working-tree-encoding=UTF-16\n' >"$ENC_REPO/.gitattributes"
printf 'x = 1\n' >"$ENC_REPO/src/ok.py"
"$PY" -c 'open(r"'"$ENC_REPO"'/src/script.ps1", "wb").write("Write-Host hi\n".encode("utf-16"))'
commit_repo "$ENC_REPO"
enc_root_scope="$(CODE_METRICS_HOME="$TMP" print_scope "$ENC_REPO" --all)"
assert_eq "working-tree-encoding=UTF-16 checkout is dropped at repo root" $'other\t.gitattributes\npython\tsrc/ok.py' "$enc_root_scope"
enc_sub_scope="$(CODE_METRICS_HOME="$TMP" print_scope "$ENC_REPO/src" --all)"
assert_eq "working-tree-encoding=UTF-16 checkout is dropped from subdirectory" $'other\t../.gitattributes\npython\tok.py' "$enc_sub_scope"

ORG_REPO="$TMP/org-record-repo"
STANDARDS="$TMP/standards"
mkdir -p "$ORG_REPO/docs/conventions" "$STANDARDS/docs/conventions/ecosystems"
printf 'standards_repository: acme/standards\n' >"$ORG_REPO/docs/conventions/source-control.yaml"
printf 'x = 1\n' >"$ORG_REPO/a.pyx"
printf 'globs: ["*.pyx"]\n' >"$STANDARDS/docs/conventions/ecosystems/python.org.yaml"
merge_repo() {
  commit_repo "$1"
  git -C "$1" update-ref refs/remotes/origin/main HEAD
}
merge_repo "$ORG_REPO"
merge_repo "$STANDARDS"
org_scope="$(CODE_METRICS_HOME="$TMP" STANDARDS_DIR="$STANDARDS" print_scope "$ORG_REPO" a.pyx)"
assert_eq "an audit reads the globs of the organization's record" $'python\ta.pyx' "$org_scope"
printf 'check-cmd: "go vet"\n' >"$STANDARDS/docs/conventions/ecosystems/go.org.yaml"
merge_repo "$STANDARDS"
org_scope="$(CODE_METRICS_HOME="$TMP" STANDARDS_DIR="$STANDARDS" print_scope "$ORG_REPO" a.pyx)"
assert_eq "an audit reads no organization record while one of them has no globs, as setup check says" $'other\ta.pyx' "$org_scope"

printf '%d cases, %d failed\n' "$CASE_NUM" "$FAILED"
exit "$FAILED"
