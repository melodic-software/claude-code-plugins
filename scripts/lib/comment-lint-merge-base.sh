# shellcheck shell=bash disable=SC2154

comment_lint_merge_base_diff() {
  local d="$out.cl" f files home head remotes std="" rc=0 policy=components/comment-policy/comment-policy.org.yaml
  head="$(git rev-parse HEAD)" &&
    git -c init.defaultBranch=lint init --quiet --template= "$d" &&
    printf '%s\n' "$(cd "$(git rev-parse --git-common-dir)/objects" && pwd -P)" >"$d/.git/objects/info/alternates" &&
    git -C "$d" update-ref --no-deref HEAD "$merge_base" &&
    git -C "$d" read-tree "$head" || return 2
  copy_from_merge_base() {
    if git cat-file -e "$merge_base:$1" 2>/dev/null; then
      mkdir -p "$d/$(dirname "$1")" && git show "$merge_base:$1" >"$d/$1"
    fi
  }
  copy_from_merge_base AGENTS.md && copy_from_merge_base CLAUDE.md || return 2
  home="$(bash "$tools/plugins/code-tidying/lib/resolve-convention-home.sh" --root "$d" --ref "$merge_base" 2>/dev/null)" || home=""
  [[ -n "$home" && "$home" != /* && "$home" != *..* ]] || home=docs/conventions
  files="$(bash "$tools/plugins/code-tidying/scripts/comment-settings.sh" --files)" || return 2
  while IFS= read -r f; do
    copy_from_merge_base "${home%/}/$f" || return 2
  done <<<"$files"
  remotes="$(git rev-parse --path-format=absolute --git-common-dir)/info/lefthook-remotes"
  if [[ ! -f "$d/${home%/}/${policy##*/}" ]]; then
    if std="$(org_config "$policy" "$d")"; then
      std="$(cd "${std%"/$policy"}" >/dev/null && pwd)" || return 2
    elif [[ -d "$remotes" ]]; then
      mkdir -p "$d/.git/info" && ln -s "$remotes" "$d/.git/info/lefthook-remotes" || return 2
    fi
  fi
  (cd "$d" && STANDARDS_DIR="$std" AI_AGENT=ci sh "$tools/$comment_lint") >"$d/.git/lint.log" 2>&1 || rc=$?
  cat "$d/.git/lint.log"
  sed -n 's/^code-tidying: \(.*; the comment lint did not run\)$/SKIP \1/p' "$d/.git/lint.log"
  return "$rc"
}
