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

[[ $# -eq 2 && "$1" != -* && "$2" != -* ]] || usage
ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || usage
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=lib/gate-entry.sh
. "$SCRIPT_DIR/lib/gate-entry.sh" || exit 2
# shellcheck source=lib/standards-cache.sh
. "$SCRIPT_DIR/lib/standards-cache.sh" || exit 2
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
  [[ -f "$cfg" ]] || continue
  plugin_dir="${cfg#"$ROOT"/}"
  plugin_dir="${plugin_dir%/git-hooks/lefthook-remote.yml}"
  while IFS=$'\037' read -r name group script globs; do
    [[ -n "${want[$name]:-}" || (-n "$group" && -n "${want[$group]:-}") ]] || continue
    # shellcheck disable=SC2016 # matches the shim's literal text
    target="$(sed -n 's#^exec sh "${src%/\*}/../remote-entry.sh" pre-commit [^ ]* "${src%/\*}/../../\(plugins/[^"]*\)".*#\1#p' "$ROOT/.lefthook/pre-commit/$script" 2>/dev/null)"
    [[ -n "$target" ]] || {
      echo "EXCLUDED HOOK JOBS: no .lefthook/pre-commit/$script shim names a plugin script for $name." >&2
      exit 2
    }
    jobs+=("plugin"$'\037'"$name"$'\037'"$target"$'\037'"sh"$'\037'"$plugin_dir"$'\037'"$globs"$'\037'"")
  done < <(awk '
    function flush() {
      if (script != "") {
        print name "\037" group "\037" script "\037" globs
        script = ""; globs = ""
      }
    }
    /^[^ #]/ { flush(); ev = $0; sub(/:.*/, "", ev); in_glob = 0; next }
    ev != "pre-commit" { next }
    /^[ \t]+group:/ { flush(); group = name; in_glob = 0; next }
    /^[ \t]*- name:/ {
      flush(); in_glob = 0
      name = $0; sub(/^[^:]*:[ \t]*/, "", name)
      if (match($0, /^[ \t]*/) && RLENGTH <= 4) group = ""
      next
    }
    /^[ \t]+script:/ { in_glob = 0; script = $0; sub(/^[^:]*:[ \t]*/, "", script); next }
    /^[ \t]+glob:/ {
      v = $0; sub(/^[^:]*:[ \t]*/, "", v); gsub(/["\047]/, "", v)
      if (v != "" && v !~ /^#/) { globs = (globs == "" ? v : globs "," v); in_glob = 0 }
      else { in_glob = 1 }
      next
    }
    in_glob && /^[ \t]+-[ \t]+/ {
      v = $0; sub(/^[ \t]+-[ \t]+/, "", v); gsub(/["\047]/, "", v)
      globs = (globs == "" ? v : globs "," v)
      next
    }
    in_glob && /^[ \t]+[^ \t#]/ { in_glob = 0 }
    END { flush() }' "$cfg")
done

std_dir=""
mapfile -t remote_cfgs < <(standards_cache::remote_configs "$ROOT/lefthook.yml")
if ((${#remote_cfgs[@]} > 0)); then
  std_dir="$(standards_cache::dir "$ROOT" 2>/dev/null || true)"
  if [[ -n "$std_dir" ]]; then
    for rcfg in "${remote_cfgs[@]}"; do
      [[ -f "$std_dir/$rcfg" ]] || continue
      while IFS=$'\037' read -r name group script runner args globs excludes; do
        [[ -n "${want[$name]:-}" || (-n "$group" && -n "${want[$group]:-}") ]] || continue
        [[ -f "$std_dir/.lefthook/pre-commit/$script" ]] || {
          echo "EXCLUDED HOOK JOBS: standards remote script .lefthook/pre-commit/$script not found for $name." >&2
          exit 2
        }
        jobs+=("remote"$'\037'"$name"$'\037'"$script"$'\037'"${runner:-sh}"$'\037'"$args"$'\037'"$globs"$'\037'"$excludes")
      done < <(awk '
        function val(line) {
          sub(/^[^:]*:[ \t]*/, "", line)
          sub(/[ \t]+#.*/, "", line)
          gsub(/^["\047]|["\047][ \t]*$/, "", line)
          return line
        }
        function flush() {
          if (script != "") printf "%s\037%s\037%s\037%s\037%s\037%s\037%s\n", name, group, script, runner, args, globs, excludes
          name = ""; script = ""; runner = ""; args = ""; globs = ""; excludes = ""
        }
        BEGIN { gind = -1; in_list = "" }
        /^[^ #]/ { flush(); ev = $0; sub(/:.*/, "", ev); gind = -1; group = ""; in_list = ""; next }
        ev != "pre-commit" { next }
        /^[ \t]*(#|$)/ { next }
        in_list != "" {
          match($0, /^[ \t]*/)
          if (RLENGTH >= list_ind && $0 ~ /^[ \t]*-[ \t]+/) {
            item = $0
            sub(/^[ \t]*-[ \t]+/, "", item)
            sub(/[ \t]+#.*/, "", item)
            gsub(/^["\047]|["\047][ \t]*$/, "", item)
            if (in_list == "glob" && item != "") globs = (globs == "" ? item : globs "\036" item)
            else if (in_list == "exclude" && item != "") excludes = (excludes == "" ? item : excludes "\036" item)
            next
          }
          in_list = ""
        }
        /^[ \t]*-[ \t]/ {
          flush()
          match($0, /^[ \t]*/)
          item_ind = RLENGTH
          if (gind >= 0 && item_ind <= gind) { gind = -1; group = "" }
          sub(/-/, " ")
        }
        /^[ \t]+group:/ { group = name; gind = item_ind; name = ""; next }
        /^[ \t]+(tags|glob|exclude|skip):/ {
          match($0, /^[ \t]*/)
          list_ind = RLENGTH
          k = $0; sub(/^[ \t]+/, "", k); sub(/:.*/, "", k)
          v = val($0)
          if (v == "") { in_list = k }
          else if (k == "glob") { globs = (globs == "" ? v : globs "\036" v) }
          else if (k == "exclude") { excludes = (excludes == "" ? v : excludes "\036" v) }
          next
        }
        /^[ \t]+name:/ { name = val($0); next }
        /^[ \t]+script:/ { script = val($0); next }
        /^[ \t]+runner:/ { runner = val($0); next }
        /^[ \t]+args:/ { args = val($0); next }
        END { flush() }
      ' "$std_dir/$rcfg")
    done
  fi
fi

wt_root="$(mktemp -d)" || exit 2
wt="$wt_root/work"
trap 'git -C "$ROOT" worktree remove --force "$wt" >/dev/null 2>&1; rm -rf "${wt_root:?}"' EXIT
git -C "$ROOT" worktree add -q --detach "$wt" "$head" || exit 2
git -C "$wt" reset -q --soft "$mb" || exit 2
before="$(git -C "$wt" write-tree)" || exit 2

std_link=""
if [[ -n "$std_dir" ]]; then
  mkdir -p "$wt_root/info/lefthook-remotes" || exit 2
  std_link="$wt_root/info/lefthook-remotes/standards"
  ln -s "$std_dir" "$std_link" || exit 2
fi

mapfile -t staged_files < <(git -C "$wt" diff --cached --name-only --diff-filter=ACMR 2>/dev/null)
mapfile -t changed_files < <(git -C "$wt" diff --cached --name-only)

job_matches_change() {
  local plugin_dir="$1" globs="$2" f g base ext_list ext
  [[ -n "$globs" ]] || return 0
  for f in "${changed_files[@]}"; do
    case "$f" in
      lefthook.yml | .lefthook/* | "$plugin_dir"/*) return 0 ;;
      *) ;;
    esac
  done
  local -a patterns=()
  local cur="" depth=0 i ch
  for ((i = 0; i < ${#globs}; i++)); do
    ch="${globs:i:1}"
    if [[ "$ch" == "{" ]]; then
      ((depth++))
      cur+="$ch"
    elif [[ "$ch" == "}" ]]; then
      ((depth > 0 && depth--))
      cur+="$ch"
    elif [[ "$ch" == "," && "$depth" -eq 0 ]]; then
      [[ -n "$cur" ]] && patterns+=("$cur")
      cur=""
    else
      cur+="$ch"
    fi
  done
  [[ -n "$cur" ]] && patterns+=("$cur")
  for g in "${patterns[@]}"; do
    g="${g#\*\*/}"
    if [[ "$g" == *"{"*"}"* ]]; then
      local prefix="${g%%\{*}"
      local rest="${g#*\{}"
      ext_list="${rest%%\}*}"
      local suffix="${rest#*\}}"
      local -a alts=()
      IFS=',' read -r -a alts <<<"$ext_list"
      for ext in "${alts[@]}"; do
        local pat="${prefix}${ext}${suffix}"
        for f in "${changed_files[@]}"; do
          base="${f##*/}"
          # shellcheck disable=SC2053 # intentional glob pattern matching
          if [[ "$f" == $pat || "$f" == */$pat || "$base" == $pat ]]; then
            return 0
          fi
        done
      done
    else
      for f in "${changed_files[@]}"; do
        base="${f##*/}"
        # shellcheck disable=SC2053 # intentional glob pattern matching
        if [[ "$f" == $g || "$f" == */$g || "$base" == $g ]]; then
          return 0
        fi
      done
    fi
  done
  return 1
}

failed=0
ran=0
skipped=0
for line in "${jobs[@]}"; do
  IFS=$'\037' read -r kind name target runner args globs excludes <<<"$line"
  if [[ "$kind" == remote ]]; then
    echo "== $name"
    if [[ "$args" == *"{staged_files}"* ]]; then
      matched=()
      if ((${#staged_files[@]} > 0)); then
        mapfile -t matched < <(printf '%s\n' "${staged_files[@]}" | standards_cache::filter_paths "$globs" "$excludes")
      fi
      if ((${#matched[@]} == 0)); then
        echo "  (no matching staged files)"
        ((skipped++))
        continue
      fi
      ((ran++))
      if ! (cd "$wt" && AI_AGENT=1 "$runner" "$std_link/.lefthook/pre-commit/$target" "${matched[@]}"); then
        echo "FAIL: $name exited non-zero on the change." >&2
        failed=1
      fi
    else
      ((ran++))
      if ! (cd "$wt" && AI_AGENT=1 "$runner" "$std_link/.lefthook/pre-commit/$target"); then
        echo "FAIL: $name exited non-zero on the change." >&2
        failed=1
      fi
    fi
  else
    if ! job_matches_change "$args" "$globs"; then
      echo "== $name (skipped: no matching changed files)"
      ((skipped++))
      continue
    fi
    echo "== $name"
    ((ran++))
    if ! (cd "$wt" && AI_AGENT=1 sh "$wt/$target"); then
      echo "FAIL: $name exited non-zero on the change." >&2
      failed=1
    fi
  fi
done
after="$(git -C "$wt" write-tree)" || exit 2
if [[ "$after" != "$before" ]]; then
  echo "FAIL: these files are not formatted; run the formatter and commit the result:" >&2
  git -C "$wt" diff --name-only "$before" "$after" | sed 's/^/  /' >&2
  failed=1
fi
((failed)) && exit 1
echo "EXCLUDED HOOK JOBS: $ran job(s) pass on the change ($skipped skipped by glob)."
