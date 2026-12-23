#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE

usage() {
  cat >&2 <<'EOF'
Run, in CI, the pre-commit jobs a local commit here does not run, on a change's whole diff.

  scripts/check-excluded-hook-jobs.sh <head> <base>
  scripts/check-excluded-hook-jobs.sh --scope-only <head> <base>

- Each job the root lefthook.yml names in exclude_tags, from the standards remote.
  standards-comment-lint is left to run-checks, which lints comments on every change. A name
  that no loaded config defines fails.
- Each plugin job scripts/plugin-hook-ci-jobs.txt lists, when the change touches
  plugins/*/git-hooks/, plugins/*/lib/git-hooks/, an asset a plugin's git-hooks/entries.json
  lists, lib/git-hooks/, .lefthook/, that list or this script. One marked every-change also
  runs on any other change that matches its glob.

Checks <head> out in a throwaway worktree, soft-resets it to the merge base of <head>
and <base> so the change is the staged diff, and runs each job there in config order, as
lefthook would. A job that exits non-zero, or that rewrites a file, fails the check.
A missing tool fails too (AI_AGENT=1).

--scope-only runs no job. It prints plugin_hooks=true or plugin_hooks=false (the form
GITHUB_OUTPUT takes): whether the change makes every listed plugin job run.

Exit 0 clean or nothing to run, 1 a failure, 2 usage or setup error.
EOF
  exit 2
}

scope_only=0
if [[ "${1:-}" == --scope-only ]]; then
  scope_only=1
  shift
fi
[[ $# -eq 2 && "$1" != -* && "$2" != -* ]] || usage
ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || usage
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=lib/gate-entry.sh
. "$SCRIPT_DIR/lib/gate-entry.sh" || exit 2
# shellcheck source=lib/standards-cache.sh
. "$SCRIPT_DIR/lib/standards-cache.sh" || exit 2
# shellcheck source=lib/read-list.sh
. "$SCRIPT_DIR/lib/read-list.sh" || exit 2
# shellcheck source=lib/plugin-hook-assets.sh
. "$SCRIPT_DIR/lib/plugin-hook-assets.sh" || exit 2
gate_entry::require_base "$1" "EXCLUDED HOOK JOBS: $1 is not a commit in this clone."
head=$1
mb="$(git -C "$ROOT" merge-base "$head" "$2" 2>/dev/null)" || usage

plugin_list=scripts/plugin-hook-ci-jobs.txt
hook_change=false
declare -A hook_asset=()
for entries in "$ROOT"/plugins/*/git-hooks/entries.json; do
  [[ -f "$entries" ]] || continue
  plugin="${entries#"$ROOT"/}"
  mapfile -d '' -t assets < <(plugin_hook_assets::list "$entries")
  wait "$!" || {
    echo "EXCLUDED HOOK JOBS: cannot read the assets in $plugin. Fix the JSON error above. Not a fix: deleting the assets list." >&2
    exit 2
  }
  for asset in "${assets[@]}"; do hook_asset["${plugin%/git-hooks/entries.json}/$asset"]=1; done
done
while IFS= read -r -d '' f; do
  [[ -z "${hook_asset[$f]:-}" ]] || {
    hook_change=true
    break
  }
  case "$f" in
    plugins/*/git-hooks/* | lib/git-hooks/* | .lefthook/* | "$plugin_list" | scripts/check-excluded-hook-jobs.sh)
      hook_change=true
      break
      ;;
    *) ;;
  esac
done < <(git -C "$ROOT" diff -z --name-only --no-renames "$mb" "$head")
if ((scope_only)); then
  echo "plugin_hooks=$hook_change"
  exit 0
fi

mapfile -t excluded < <(standards_cache::exclude_tags "$ROOT/lefthook.yml" | awk -F '\t' '$1 == "pre-commit" { print $2 }')
run_checks_covers=standards-comment-lint
declare -A want=() found=()
for x in "${excluded[@]}"; do want[$x]=1; done
selected() {
  local x
  for x in "$1" "$2"; do
    [[ -n "$x" && -n "${want[$x]:-}" ]] || continue
    found[$x]=1
    return 0
  done
  return 1
}

plugin_configs=("$ROOT"/plugins/*/git-hooks/lefthook-remote.yml)
declare -A listed=() listed_found=()
if [[ ! -f "$ROOT/$plugin_list" && -f "${plugin_configs[0]}" ]]; then
  echo "EXCLUDED HOOK JOBS: $plugin_list is missing, so no plugin git hook would run in CI. Fix: restore the file. Not a fix: an empty one." >&2
  exit 2
elif [[ -f "$ROOT/$plugin_list" ]]; then
  plugin_rows=()
  read_list::into plugin_rows "$ROOT/$plugin_list" --comments inline || exit 2
  for row in "${plugin_rows[@]}"; do
    read -r name when rest <<<"$row"
    if [[ -n "$rest" || (-n "$when" && "$when" != every-change) ]]; then
      echo "EXCLUDED HOOK JOBS: $plugin_list: want <job or group> [every-change], got: $row. Fix: write the row in that form. Not a fix: deleting the row of a job that still exists." >&2
      exit 2
    fi
    listed[$name]=${when:-hook-change}
  done
fi

jobs=()
for cfg in "${plugin_configs[@]}"; do
  [[ -f "$cfg" ]] || continue
  while IFS=$'\037' read -r name group script globs; do
    key=$name
    [[ -n "${listed[$key]:-}" ]] || key=$group
    [[ -n "$key" && -n "${listed[$key]:-}" ]] || continue
    listed_found[$key]=1
    # shellcheck disable=SC2016 # matches the shim's literal text
    target="$(sed -n 's#^exec sh "${src%/\*}/../remote-entry.sh" pre-commit [^ ]* "${src%/\*}/../../\(plugins/[^"]*\)".*#\1#p' "$ROOT/.lefthook/pre-commit/$script" 2>/dev/null)"
    [[ -n "$target" ]] || {
      echo "EXCLUDED HOOK JOBS: ${cfg#"$ROOT"/} gives $name the script $script, but .lefthook/pre-commit/$script is missing or runs no plugin script. Fix: add that shim, as the other files in .lefthook/pre-commit/ do, or correct the script name. Not a fix: taking $name off $plugin_list." >&2
      exit 2
    }
    jobs+=("plugin"$'\037'"$name"$'\037'"$target"$'\037'"${listed[$key]}"$'\037'$'\037'"$globs"$'\037')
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
      if (v != "" && v !~ /^#/) { globs = (globs == "" ? v : globs "\036" v); in_glob = 0 }
      else { in_glob = 1 }
      next
    }
    in_glob && /^[ \t]+-[ \t]+/ {
      v = $0; sub(/^[ \t]+-[ \t]+/, "", v); gsub(/["\047]/, "", v)
      globs = (globs == "" ? v : globs "\036" v)
      next
    }
    in_glob && /^[ \t]+[^ \t#]/ { in_glob = 0 }
    END { flush() }' "$cfg")
done

std_dir=""
mapfile -t remote_cfgs < <(standards_cache::remote_configs "$ROOT/lefthook.yml")
if ((${#want[@]} > 0)); then
  if ((${#remote_cfgs[@]} > 0)); then
    std_dir="$(standards_cache::dir "$ROOT" 2>/dev/null)" || {
      echo "EXCLUDED HOOK JOBS: no standards checkout, so the jobs lefthook.yml excludes cannot run. Fix: run lefthook install, or set STANDARDS_DIR to a checkout of melodic-software/standards. Not a fix: taking this check out of CI." >&2
      exit 2
    }
    for rcfg in "${remote_cfgs[@]}"; do
      [[ -f "$std_dir/$rcfg" ]] || {
        echo "EXCLUDED HOOK JOBS: lefthook.yml loads $rcfg, which $std_dir does not have. Fix: correct the path under remotes if the file moved, or update that checkout. Not a fix: dropping a file that still exists from lefthook.yml." >&2
        exit 2
      }
      while IFS=$'\037' read -r name group script runner args globs excludes; do
        selected "$name" "$group" || continue
        [[ "$name" != "$run_checks_covers" ]] || continue
        [[ -f "$std_dir/.lefthook/pre-commit/$script" ]] || {
          echo "EXCLUDED HOOK JOBS: $rcfg gives $name the script $script, but $std_dir/.lefthook/pre-commit/ does not have it. Fix: check out a standards commit that has both. Not a fix: taking $name off exclude_tags." >&2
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

unmatched=0
for x in "${excluded[@]}"; do
  [[ -z "${found[$x]:-}" ]] || continue
  unmatched=1
  echo "FAIL: lefthook.yml: pre-commit exclude_tags names $x, but no job or group of a config it loads has that name, so CI cannot run what it leaves out. Fix: delete the name if its job is gone, correct it, or, if it is a tag, name the jobs instead. Not a fix: deleting the name of a job that was only renamed." >&2
done
for x in "${!listed[@]}"; do
  [[ -z "${listed_found[$x]:-}" ]] || continue
  unmatched=1
  echo "FAIL: $plugin_list names $x, but no plugins/*/git-hooks/lefthook-remote.yml has a job or group with that name. Fix: delete the row if the job is gone, or correct the name. Not a fix: deleting the row of a job that was only renamed." >&2
done
((unmatched)) && exit 1

mapfile -d '' -t staged_files < <(git -C "$ROOT" diff -z --name-only --diff-filter=ACMR "$mb" "$head")
matching_files() { ((${#staged_files[@]} == 0)) || printf '%s\n' "${staged_files[@]}" | standards_cache::filter_paths "$1" "$2"; }

wt_root="$(mktemp -d)" || exit 2
wt="$wt_root/work"
std_link="$wt_root/info/lefthook-remotes/standards"
trap 'git -C "$ROOT" worktree remove --force "$wt" >/dev/null 2>&1; rm -rf "${wt_root:?}"' EXIT
check_out_change() {
  [[ ! -e "$wt" ]] || return 0
  git -C "$ROOT" worktree add -q --detach "$wt" "$head" || return 1
  git -C "$wt" reset -q --soft "$mb" && git -C "$wt" add -u || return 1
  before="$(git -C "$wt" write-tree)" || return 1
  [[ -n "$std_dir" ]] || return 0
  mkdir -p "${std_link%/*}" && ln -s "$std_dir" "$std_link"
}

before=""
failed=0
ran=0
skipped=0
skip_job() {
  echo "== $1 (skipped: $2)"
  ((skipped++))
}
run_job() {
  local name=$1 source=$2 rc=0 after f
  shift 2
  check_out_change || exit 2
  echo "== $name"
  ((ran++))
  (cd "$wt" && AI_AGENT=1 "$@") || rc=$?
  if ((rc)); then
    failed=1
    echo "FAIL: $name ($source) exited $rc on this change. Fix what it reports above and commit. Not a fix: taking the job off the list that runs it here, or suppressing the finding." >&2
  fi
  git -C "$wt" add -u && after="$(git -C "$wt" write-tree)" || exit 2
  [[ "$after" != "$before" ]] || return 0
  failed=1
  while IFS= read -r -d '' f; do
    echo "FAIL: $f: $name ($source) rewrote it, so it is not formatted. Fix: make the change below and commit it. Not a fix: excluding the file." >&2
    git -C "$wt" --literal-pathspecs diff --no-color --no-ext-diff "$before" "$after" -- "$f" >&2
  done < <(git -C "$wt" diff -z --name-only "$before" "$after")
  before=$after
}
for line in "${jobs[@]}"; do
  IFS=$'\037' read -r kind name target how args globs excludes <<<"$line"
  mapfile -t matched < <(matching_files "$globs" "$excludes")
  if [[ "$kind" == plugin ]]; then
    if [[ "$hook_change" == false && "$how" != every-change ]]; then
      skip_job "$name" "the change touches no plugin hook code"
    elif [[ "$hook_change" == false ]] && ((${#matched[@]} == 0)); then
      skip_job "$name" "no matching changed files"
    else
      run_job "$name" "$target" sh "$wt/$target"
    fi
    continue
  fi
  cmd=("$how" "$std_link/.lefthook/pre-commit/$target")
  if [[ "$args" == *"{staged_files}"* ]]; then
    ((${#matched[@]})) || {
      skip_job "$name" "no matching changed files"
      continue
    }
    cmd+=("${matched[@]}")
  fi
  run_job "$name" "standards .lefthook/pre-commit/$target" "${cmd[@]}"
done
((failed)) && exit 1
echo "EXCLUDED HOOK JOBS: $ran job(s) pass on the change ($skipped skipped)."
