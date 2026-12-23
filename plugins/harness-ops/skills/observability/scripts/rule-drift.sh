#!/usr/bin/env bash
# Exit: 0 no drift; 1 drift found; 2 cannot evaluate (bad argument, not a git work tree, no rules).

set -uo pipefail

usage() {
  cat <<'EOF'
rule-drift.sh: list paths that .claude/rules/*.md cite in inline code but the repository does not track.

Usage:
  rule-drift.sh [--root <path>] [--help]

  --root <path>  the repository to check (default: the current git work tree)

A citation counts as a path of this repository unless its paragraph qualifies it: "a plugin's
`path`" (relative to some plugin) or "`path` in `owner/repo`" where owner is not a tracked
top-level entry here (a file in another repository).

Output: one "DRIFT: <rule> cites <path>: not tracked" line per drift, or "No drift detected.",
then "checked: <n> citation(s)".

Exit: 0 no drift; 1 drift found; 2 cannot evaluate (bad argument, not a git work tree, no rules).
EOF
}

ROOT=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    --root)
      if [[ $# -lt 2 ]]; then
        echo "ERROR: --root needs a path" >&2
        exit 2
      fi
      ROOT="$2"
      shift 2
      ;;
    *)
      echo "ERROR: unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

ROOT="$(git -C "${ROOT:-.}" rev-parse --show-toplevel 2>/dev/null)" || {
  echo "ERROR: not a git work tree: ${ROOT:-.}" >&2
  exit 2
}
shopt -s nullglob
rules=("$ROOT"/.claude/rules/*.md)
if [[ ${#rules[@]} -eq 0 ]]; then
  echo "ERROR: no rules: $ROOT/.claude/rules/*.md" >&2
  exit 2
fi

citations() {
  awk '
    function flush(   rest, path, q, after, key) {
      rest = para
      while (match(rest, /`[A-Za-z0-9_.\/-]+\.(cs|sh|ts|py|md|json)`/)) {
        path = substr(rest, RSTART + 1, RLENGTH - 2)
        after = substr(rest, RSTART + RLENGTH)
        rest = after
        q = ""
        if (index(para, "plugin'"'"'s `" path "`")) q = "plugin"
        else if (match(after, /^[ ]+in[ ]+`[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+`/)) {
          q = substr(after, RSTART, RLENGTH)
          sub(/^[ ]+in[ ]+`/, "", q)
          sub(/`$/, "", q)
          q = "repo:" q
        }
        key = rule "\t" path "\t" q
        if (!(key in seen)) { seen[key] = 1; print key }
      }
      para = ""
    }
    FNR == 1 { if (rule != "") flush(); rule = FILENAME; sub(/.*\//, "", rule) }
    { sub(/\r$/, "") }
    /^[ \t]*$/ { flush(); next }
    { para = (para == "") ? $0 : para " " $0 }
    END { flush() }
  ' "${rules[@]}"
}

cited=()
declare -A tracked=() owner_tracked=()
while IFS=$'\t' read -r rule path qualifier; do
  cited+=("$rule"$'\t'"$path"$'\t'"$qualifier")
  [[ "$qualifier" == plugin ]] || tracked["$path"]=0
done < <(citations)
if ((${#tracked[@]})); then
  while IFS= read -r -d '' path; do
    tracked["$path"]=1
  done < <(git -C "$ROOT" ls-files -z -- "${!tracked[@]}" 2>/dev/null)
fi

checked=0
drift=0
for citation in ${cited+"${cited[@]}"}; do
  IFS=$'\t' read -r rule path qualifier <<<"$citation"
  checked=$((checked + 1))
  [[ "$qualifier" == plugin ]] && continue
  if [[ "$qualifier" == repo:* ]]; then
    owner="${qualifier#repo:}"
    owner="${owner%%/*}"
    [[ -n "${owner_tracked[$owner]+set}" ]] || owner_tracked["$owner"]="$(git -C "$ROOT" ls-files -- "$owner" | head -n 1)"
    [[ -z "${owner_tracked[$owner]}" ]] && continue
  fi
  if [[ "${tracked[$path]}" == 0 ]] && ! git -C "$ROOT" ls-files --error-unmatch -- "$path" >/dev/null 2>&1; then
    printf 'DRIFT: %s cites %s: not tracked\n' "$rule" "$path"
    drift=1
  fi
done

[[ $drift -eq 0 ]] && echo "No drift detected."
printf 'checked: %d citation(s)\n' "$checked"
exit "$drift"
