#!/usr/bin/env bash
# docs/adr/0072-place-each-check-by-coverage-cost-and-model-facing-output.md
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE

usage() {
  cat >&2 <<'EOF'
Run, in CI, every pre-commit job the root lefthook.yml takes out of the local hook with
exclude_tags (over the 3 s hook budget, ADR 0072), on a change's whole diff.

  scripts/check-excluded-hook-jobs.sh <head> <base>

Checks <head> out in a throwaway worktree, soft-resets it to the merge base of <head>
and <base> so the change is the staged diff, and runs each excluded job's script from
plugins/*/git-hooks/ (the one its .lefthook/pre-commit/ shim names) in config order, as
lefthook would. A job that exits non-zero, or a formatter that rewrites a staged file,
fails the check; the rewritten files are listed. A missing tool fails too (AI_AGENT=1).

Exit 0 clean or nothing excluded, 1 a failure, 2 usage or setup error.
EOF
  exit 2
}

(($# == 2)) && [[ "$1" != -* && "$2" != -* ]] || usage
ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || usage
# shellcheck source=lib/gate-entry.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib/gate-entry.sh" || exit 2
gate_entry::require_base "$1" "EXCLUDED HOOK JOBS: $1 is not a commit in this clone."
head=$1
mb="$(git -C "$ROOT" merge-base "$head" "$2" 2>/dev/null)" || usage

mapfile -t excluded < <(awk '
  function emit(v, a, n, i) {
    sub(/[ \t]+#.*/, "", v); gsub(/[][\042\047]/, "", v)
    n = split(v, a, /[ \t]*,[ \t]*|[ \t]+/)
    for (i = 1; i <= n; i++) if (a[i] != "") print a[i]
  }
  /^[^ #]/ { ev = $0; sub(/:.*/, "", ev); on = 0; next }
  ev != "pre-commit" { next }
  /^[ \t]+exclude_tags:/ { v = $0; sub(/^[^:]*:[ \t]*/, "", v); on = (v == "" || v ~ /^#/); if (!on) emit(v); next }
  on && /^[ \t]+-[ \t]/ { v = $0; sub(/^[ \t]+-[ \t]+/, "", v); emit(v); next }
  on && /^[ \t]+[^ \t#]/ { on = 0 }' "$ROOT/lefthook.yml")
if ((${#excluded[@]} == 0)); then
  echo "EXCLUDED HOOK JOBS: lefthook.yml excludes no pre-commit job."
  exit 0
fi
declare -A want=()
for x in "${excluded[@]}"; do want[$x]=1; done

jobs=()
for cfg in "$ROOT"/plugins/*/git-hooks/lefthook-remote.yml; do
  while IFS=$'\037' read -r name group script; do
    [[ -n "${want[$name]:-}" || (-n "$group" && -n "${want[$group]:-}") ]] || continue
    # shellcheck disable=SC2016 # matches the shim's literal text
    target="$(sed -n 's#^exec sh "${src%/\*}/../remote-entry.sh" pre-commit [^ ]* "${src%/\*}/../../\(plugins/[^"]*\)".*#\1#p' "$ROOT/.lefthook/pre-commit/$script" 2>/dev/null)"
    [[ -n "$target" ]] || {
      echo "EXCLUDED HOOK JOBS: no .lefthook/pre-commit/$script shim names a plugin script for $name." >&2
      exit 2
    }
    jobs+=("$name"$'\t'"$target")
  done < <(awk '
    /^[^ #]/ { ev = $0; sub(/:.*/, "", ev); next }
    ev != "pre-commit" { next }
    /^[ \t]+group:/ { group = name; next }
    /^[ \t]*- name:/ { name = $0; sub(/^[^:]*:[ \t]*/, "", name); if (match($0, /^[ \t]*/) && RLENGTH <= 4) group = "" }
    /^[ \t]+script:/ { s = $0; sub(/^[^:]*:[ \t]*/, "", s); print name "\037" group "\037" s }' "$cfg")
done

wt="$(mktemp -d)" || exit 2
trap 'git -C "$ROOT" worktree remove --force "$wt" >/dev/null 2>&1; rm -rf "${wt:?}"' EXIT
git -C "$ROOT" worktree add -q --detach "$wt" "$head" || exit 2
git -C "$wt" reset -q --soft "$mb" || exit 2
before="$(git -C "$wt" write-tree)" || exit 2

failed=0
for line in "${jobs[@]}"; do
  IFS=$'\t' read -r name target <<<"$line"
  echo "== $name"
  if ! (cd "$wt" && AI_AGENT=1 sh "$wt/$target"); then
    echo "FAIL: $name exited non-zero on the change." >&2
    failed=1
  fi
done
after="$(git -C "$wt" write-tree)" || exit 2
if [[ "$after" != "$before" ]]; then
  echo "FAIL: these files are not formatted; run the formatter and commit the result:" >&2
  git -C "$wt" diff --name-only "$before" "$after" | sed 's/^/  /' >&2
  failed=1
fi
((failed)) && exit 1
echo "EXCLUDED HOOK JOBS: ${#jobs[@]} job(s) pass on the change."
