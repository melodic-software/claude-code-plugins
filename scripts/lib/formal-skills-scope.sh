# shellcheck shell=bash

FORMAL_SKILLS_DIR=scripts/skills

FORMAL_SKILLS_UNCHANGED_SUFFIX=.unchanged

formal_skills::covered_paths() {
  local dir="$1" sync
  for sync in "$dir/$FORMAL_SKILLS_DIR"/formal-*/sync.yaml; do
    [[ -f "$sync" ]] || continue
    awk '
      /^[[:space:]]*(#.*)?$/ { next }
      /^[[:space:]]*(-[[:space:]]+)?covers:/ {
        if ($0 !~ /covers:[[:space:]]*$/) { unread = 1; exit }
        in_covers = 1; next
      }
      in_covers && /^[[:space:]]*-[[:space:]]+[A-Za-z0-9_.\/-]+[[:space:]]*$/ { print $2; read++; next }
      in_covers && /^[[:space:]]*-/ { unread = 1; exit }
      { in_covers = 0 }
      END { exit (unread || !read) }
    ' "$sync" || return 1
  done
}

formal_skills::mark_if_unchanged() {
  local target_dir="$1" dir="$2" from="$3" to="$4" listed changed
  local -a paths=()
  listed="$(formal_skills::covered_paths "$dir")" || return 0
  [[ -z "$listed" ]] || mapfile -t paths <<<"$listed"
  changed="$(GIT_NO_LAZY_FETCH=1 git -C "$dir" --literal-pathspecs diff --no-ext-diff --no-renames --name-only \
    "$from" "$to" -- "$FORMAL_SKILLS_DIR" ${paths[@]+"${paths[@]}"} 2>/dev/null)" || return 0
  [[ -n "$changed" ]] || : >"$target_dir$FORMAL_SKILLS_UNCHANGED_SUFFIX"
}
