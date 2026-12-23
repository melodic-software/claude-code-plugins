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

declare -A want=()
while IFS=$'\t' read -r ev x; do
  [[ "$ev" != pre-commit ]] || want[$x]=1
done < <(standards_cache::exclude_tags "$ROOT/lefthook.yml")
if ((${#want[@]} == 0)); then
  echo "EXCLUDED HOOK JOBS: lefthook.yml excludes no pre-commit job."
  exit 0
fi
wanted_script() {
  local ev="$1" kind="$2" name="$3" group="$4"
  [[ "$ev" == pre-commit && "$kind" == script ]] || return 1
  [[ -n "${want[$name]:-}" || (-n "$group" && -n "${want[$group]:-}") ]]
}

jobs=()
for cfg in "$ROOT"/plugins/*/git-hooks/lefthook-remote.yml; do
  [[ -f "$cfg" ]] || continue
  plugin_dir="${cfg#"$ROOT"/}"
  plugin_dir="${plugin_dir%/git-hooks/lefthook-remote.yml}"
  while IFS=$'\037' read -r _ ev name _ kind script group _ _ _ globs _; do
    wanted_script "$ev" "$kind" "$name" "${group#:}" || continue
    # shellcheck disable=SC2016 # matches the shim's literal text
    target="$(sed -n 's#^exec sh "${src%/\*}/../remote-entry.sh" pre-commit [^ ]* "${src%/\*}/../../\(plugins/[^"]*\)".*#\1#p' "$ROOT/.lefthook/pre-commit/$script" 2>/dev/null)"
    [[ -n "$target" ]] || {
      echo "EXCLUDED HOOK JOBS: no .lefthook/pre-commit/$script shim names a plugin script for $name." >&2
      exit 2
    }
    jobs+=("plugin"$'\037'"$name"$'\037'"$target"$'\037'$'\037'$'\037'"$globs"$'\037'$'\037'"$plugin_dir")
  done < <(standards_cache::jobs "" "$cfg")
done

std_dir=""
mapfile -t remote_cfgs < <(standards_cache::remote_configs "$ROOT/lefthook.yml")
if ((${#remote_cfgs[@]} > 0)); then
  std_dir="$(standards_cache::dir "$ROOT" 2>/dev/null || true)"
  if [[ -n "$std_dir" ]]; then
    for rcfg in "${remote_cfgs[@]}"; do
      [[ -f "$std_dir/$rcfg" ]] || continue
      while IFS=$'\037' read -r _ ev name runner kind script group _ _ args globs excludes; do
        wanted_script "$ev" "$kind" "$name" "${group#:}" || continue
        [[ -f "$std_dir/.lefthook/pre-commit/$script" ]] || {
          echo "EXCLUDED HOOK JOBS: standards remote script .lefthook/pre-commit/$script not found for $name." >&2
          exit 2
        }
        jobs+=("remote"$'\037'"$name"$'\037'"$script"$'\037'"${runner:-sh}"$'\037'"$args"$'\037'"$globs"$'\037'"$excludes")
      done < <(standards_cache::jobs "" "$std_dir/$rcfg")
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
  local plugin_dir="$1" globs="$2" f g ext pat
  [[ -n "$globs" ]] || return 0
  for f in "${changed_files[@]}"; do
    case "$f" in
      lefthook.yml | .lefthook/* | "$plugin_dir"/*) return 0 ;;
      *) ;;
    esac
  done
  local -a patterns=() alts=() exts=()
  IFS=$'\036' read -r -a patterns <<<"$globs"
  for g in "${patterns[@]}"; do
    g="${g#\*\*/}"
    alts=("$g")
    if [[ "$g" == *"{"*"}"* ]]; then
      local rest="${g#*\{}"
      IFS=',' read -r -a exts <<<"${rest%%\}*}"
      alts=()
      for ext in "${exts[@]}"; do alts+=("${g%%\{*}${ext}${rest#*\}}"); done
    fi
    for pat in "${alts[@]}"; do
      for f in "${changed_files[@]}"; do
        # shellcheck disable=SC2053 # intentional glob pattern matching
        [[ "$f" == $pat || "$f" == */$pat ]] && return 0
      done
    done
  done
  return 1
}

failed=0
ran=0
skipped=0
for line in "${jobs[@]}"; do
  IFS=$'\037' read -r kind name target runner args globs excludes plugin_dir <<<"$line"
  if [[ "$kind" == remote ]]; then
    echo "== $name"
    cmd=("$runner" "$std_link/.lefthook/pre-commit/$target")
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
      cmd+=("${matched[@]}")
    fi
  else
    if ! job_matches_change "$plugin_dir" "$globs"; then
      echo "== $name (skipped: no matching changed files)"
      ((skipped++))
      continue
    fi
    echo "== $name"
    cmd=(sh "$wt/$target")
  fi
  ((ran++))
  if ! (cd "$wt" && AI_AGENT=1 "${cmd[@]}"); then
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
echo "EXCLUDED HOOK JOBS: $ran job(s) pass on the change ($skipped skipped by glob)."
