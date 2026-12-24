# shellcheck shell=bash disable=SC2154

comment_lint_merge_base_diff() {
  local d="$out.cl" f files home head remotes std="" repair="" level="" rc=0 level_rc=0 settings_refused=4
  local policy=components/comment-policy/comment-policy.org.yaml
  head="$(git rev-parse HEAD)" &&
    git -c init.defaultBranch=lint init --quiet --template= "$d" &&
    printf '%s\n' "$(cd "$(git rev-parse --git-common-dir)/objects" && pwd -P)" >"$d/.git/objects/info/alternates" &&
    git -C "$d" update-ref --no-deref HEAD "$merge_base" &&
    git -C "$d" read-tree "$head" || return 2
  copy_from_merge_base() {
    if git cat-file -e "$merge_base:$1" 2>/dev/null; then
      stage_blob "$merge_base" "$1" "$d"
    fi
  }
  copy_from_merge_base AGENTS.md && copy_from_merge_base CLAUDE.md && copy_from_merge_base automation.json || return 2
  home="$(bash "$tools/plugins/code-tidying/lib/resolve-convention-home.sh" --root "$d" --ref "$merge_base" 2>/dev/null)" || home=""
  [[ -n "$home" && "$home" != /* && "$home" != *..* ]] || home=docs/conventions
  files="$(bash "$tools/plugins/code-tidying/scripts/comment-settings.sh" --files)" || return 2
  while IFS= read -r f; do
    copy_from_merge_base "${home%/}/$f" || return 2
  done <<<"$files"
  remotes="$(git rev-parse --path-format=absolute --git-common-dir)/info/lefthook-remotes"
  if std="$(org_config "$policy" "$d")"; then
    std="$(cd "${std%"/$policy"}" >/dev/null && pwd)" || return 2
  fi
  if [[ -d "$remotes" ]]; then
    mkdir -p "$d/.git/info" && ln -s "$remotes" "$d/.git/info/lefthook-remotes" || return 2
  fi
  if git show "$head:automation.json" >"$d/.git/repair.json" 2>/dev/null; then
    repair="$(cd "$d/.git" && pwd)/repair.json" || return 2
  fi
  level="$(cd "$d" && STANDARDS_DIR="$std" bash "$tools/${comment_lint%.sh}-ci.sh" --level "$head" "$merge_base" 2>"$d/.git/lint.log")" ||
    level_rc=$?
  if ((level_rc == settings_refused)); then
    rc=2
  else
    (cd "$d" && COMMENT_SETTINGS_REPAIR="$repair" COMMENT_LEVEL_REPAIR="$level" STANDARDS_DIR="$std" AI_AGENT=ci \
      sh "$tools/$comment_lint") >"$d/.git/lint.log" 2>&1 || rc=$?
  fi
  cat "$d/.git/lint.log"
  sed -n -e 's/^code-tidying: \(.*; the comment lint did not run\)$/SKIP \1/p' \
    -e 's/^comment-settings: \(.*, so no comment setting was read\. .*\)$/SKIP \1/p' "$d/.git/lint.log"
  return "$rc"
}
