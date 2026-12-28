#!/usr/bin/env bash
# Exit 0 clean, 1 findings, 2 environment or usage; findings on stderr.
set -uo pipefail

SCRIPT_DIR=.
[[ "${BASH_SOURCE[0]}" != */* ]] || SCRIPT_DIR="${BASH_SOURCE[0]%/*}/"
SCRIPT_DIR="$(cd "$SCRIPT_DIR" && pwd)" || exit 2
cd "${CHECK_DATA_ROOT:-$SCRIPT_DIR/..}" || exit 2
# shellcheck source=lib/gate-entry.sh
. "$SCRIPT_DIR/lib/gate-entry.sh" || exit 2
# shellcheck source=lib/changelog-fragments.sh
. "$SCRIPT_DIR/lib/changelog-fragments.sh" || exit 2

self="${0##*/}"
usage() {
  cat <<EOF
usage: $self [--check | --check-required <base-ref> | --check-release <base-ref> | -h | --help]
  --check                      Validate every fragment under .changes/
  --check-required <base-ref>  Verify every changed fragment-mode plugin has a fragment vs <base-ref>
  --check-release <base-ref>   Validate release PR bumps and consumed fragments vs <base-ref>
Fragment format (.changes/<plugin>/<branch-slug>-<8 hex>.md):
  YAML front matter with one key: bump: major|minor|patch|none.
  Body uses ### Added|Changed|Deprecated|Removed|Fixed|Security sections with text (no # or ## headings),
  or a one-line reason when bump is none. Create with scripts/new-changelog-fragment.sh.
EOF
}
if (($# == 1)) && [[ "$1" == "-h" || "$1" == "--help" ]]; then
  usage
  exit 0
fi
GE_FLAGS=("--check" "--check-required:ref" "--check-release:ref")
GE_BAD_REF_MSG="$self: base ref '${2-}' is not a resolvable commit."
if ! gate_entry::classify "$@"; then
  usage >&2
  exit 2
fi
mode="$GE_MODE"
base="$GE_REF"

if [[ "$mode" == --check ]]; then
  fragments=()
  if [[ -d .changes ]]; then
    mapfile -t fragments < <(find .changes -type f | LC_ALL=C sort)
  fi
  changelog_fragments::validate_all ${fragments[@]+"${fragments[@]}"}
  (($? < 2)) || exit 2
  if ((CF_INVALID > 0)); then
    echo "$CF_INVALID of ${#fragments[@]} changelog fragment(s) are invalid; front matter must set bump: major|minor|patch|none with ### Added|Changed|Deprecated|Removed|Fixed|Security sections (or a one-line reason for bump: none). Run scripts/$self --help." >&2
    gate_entry::finish 1
  fi
  echo "All ${#fragments[@]} changelog fragment(s) under .changes/ are valid."
  gate_entry::finish 0
fi

if ! jq --version >/dev/null 2>&1; then
  echo "$self: jq is required to read manifest versions; refusing to pass without it." >&2
  exit 2
fi

head_commit=HEAD
if [[ "$mode" == --check-release && "${GITHUB_EVENT_NAME:-}" == merge_group ]]; then
  if [[ -z "${CHANGELOG_PR_HEAD:-}" ]] || ! changed_files::verify_base "$CHANGELOG_PR_HEAD"; then
    echo "$self: in the merge queue --check-release reads the release from CHANGELOG_PR_HEAD, the queued pull request's head commit, which is unset or unreadable; refusing to pass without it." >&2
    exit 2
  fi
  head_commit="$CHANGELOG_PR_HEAD"
elif git rev-parse -q --verify 'HEAD^2' >/dev/null 2>&1 && git merge-base --is-ancestor 'HEAD^1' "$base" 2>/dev/null; then
  head_commit='HEAD^2'
fi
if ! merge_base="$(git merge-base "$base" "$head_commit")"; then
  echo "$self: 'git merge-base $base $head_commit' failed; refusing to pass without checking." >&2
  exit 2
fi
status_file="$(mktemp)" || exit 2
trap 'rm -f "$status_file"' EXIT
if ! git diff --name-status --no-renames -z "$merge_base" "$head_commit" >"$status_file"; then
  echo "$self: the diff from $merge_base to $head_commit failed; refusing to pass without checking." >&2
  exit 2
fi

find_possible_copies() {
  local word path name separators=$' \t\r\n#'
  local -a words=()
  local -A listed=() parts=()
  ((${#unbumped[@]})) && [[ -f scripts/shared-copies.txt ]] || return 0
  IFS="$separators" read -r -d '' -a words <scripts/shared-copies.txt
  for word in ${words[@]+"${words[@]}"}; do
    [[ -z "$word" ]] || listed["$word"]=1
  done
  words=()
  [[ ! -f scripts/shared-copy-parts.txt ]] || IFS="$separators" read -r -d '' -a words <scripts/shared-copy-parts.txt
  for word in ${words[@]+"${words[@]}"}; do
    [[ -z "${word##*/}" ]] || parts["${word##*/}"]=1
  done
  for path in "${!changed[@]}"; do
    name="${path#plugins/}"
    [[ "$path" != "$name" && -n "${unbumped[${name%%/*}]:-}" ]] || continue
    [[ -z "${listed[$path]:-}${parts[${path##*/}]:-}" ]] || possible_copies["${name%%/*}"]=1
  done
}

fragment_releases() {
  local bump
  bump="$(git show "$head_commit:$1" | changelog_fragments::bump_of -)" && [[ "$bump" != none ]]
}

registries_match_own() {
  local list
  for list in shared-copies.txt shared-copy-parts.txt; do
    [[ "$(cat "$SCRIPT_DIR/$list" 2>/dev/null)" == "$(cat "scripts/$list" 2>/dev/null)" ]] || return 1
  done
}

release_pr=""
if changelog_fragments::is_release_pr; then
  release_pr=1
fi
versioned=()
while IFS= read -r -d '' status && IFS= read -r -d '' path; do
  case "$path" in
    plugins/*/.claude-plugin/plugin.json)
      rest="${path#plugins/}"
      [[ "$rest" != "${rest%%/*}/.claude-plugin/plugin.json" ]] || versioned+=("$path")
      ;;
    docs/contracts/*/CHANGELOG.md | docs/conventions/*/CHANGELOG.md)
      ! _cf_convention "$path" || [[ "${path#docs/*/}" != "$_CF_NAME/CHANGELOG.md" ]] || versioned+=("$path")
      ;;
    *) ;;
  esac
done <"$status_file"
changelog_fragments::compare_newest "$merge_base" "$head_commit" ${versioned[@]+"${versioned[@]}"}

# Why: moving a file to an assembled destination keeps it in the plugin. The dist digest covers its release.
declare -A assembled=()
if git cat-file -e "$head_commit:shared-files.json" 2>/dev/null &&
  git diff --quiet "$head_commit" -- package.json scripts/plugin-bundles.d scripts/plugin-bundle-parts.txt; then
  while IFS=$'\t' read -r kind value; do
    case "$kind" in
      src) source_path="$value" ;;
      copy) [[ "$source_path" != .shared-files/* ]] || assembled["$value"]=1 ;;
      *) ;;
    esac
  done < <(bash "$SCRIPT_DIR/assemble-plugins.sh" --print-manifest --root "$PWD")
fi

declare -A changed=() shipped=() covered=() bumped=()
added_fragments=()
while IFS= read -r -d '' status && IFS= read -r -d '' path; do
  changed["$path"]=1
  case "$path" in
    .changes/*/*)
      rest="${path#.changes/}"
      case "$status" in
        A)
          covered["${rest%%/*}"]=1
          added_fragments+=("$path")
          ;;
        M) covered["${rest%%/*}"]=1 ;;
        *) ;;
      esac
      ;;
    plugins/*/.claude-plugin/plugin.json)
      rest="${path#plugins/}"
      name="${rest%%/*}"
      [[ "$rest" == "$name/.claude-plugin/plugin.json" ]] || {
        shipped["$name"]=1
        continue
      }
      if [[ -n "${CF_MOVED[$path]:-}" ]]; then
        bumped["$name"]=1
        [[ -n "$release_pr" ]] || shipped["$name"]=1
      fi
      [[ -z "${CF_RESHAPED[$path]:-}" ]] || shipped["$name"]=1
      ;;
    plugins/*/*)
      if [[ "$status" == D && -n "${assembled[$path]:-}" ]]; then continue; fi
      rest="${path#plugins/}"
      name="${rest%%/*}"
      [[ -n "$release_pr" && "$rest" == "$name/CHANGELOG.md" ]] || shipped["$name"]=1
      ;;
    docs/contracts/*/* | docs/conventions/*/*)
      _cf_convention "$path" || continue
      name="$_CF_NAME"
      rest="${path#docs/*/}"
      if [[ "$rest" == "$name/CHANGELOG.md" ]]; then
        [[ -z "${CF_MOVED[$path]:-}" ]] || bumped["$name"]=1
        [[ -z "$release_pr" ]] || continue
      fi
      shipped["$name"]=1
      ;;
    *) ;;
  esac
done <"$status_file"

if [[ "$mode" == --check-required ]]; then
  findings=0
  dependabot=""
  standards_sync=""
  if changelog_fragments::dependabot_only "$base"; then
    dependabot=1
  elif changelog_fragments::standards_sync_only "$base"; then
    standards_sync=1
  fi
  changelog_fragments::existing_at "$base" ${added_fragments[@]+"${added_fragments[@]}"}
  for path in ${added_fragments[@]+"${added_fragments[@]}"}; do
    if [[ -n "${CF_EXISTS[$path]:-}" ]]; then
      echo "FRAGMENT PATH TAKEN: $path already exists at $base; create a new one with scripts/new-changelog-fragment.sh." >&2
      findings=$((findings + 1))
    fi
  done
  declare -A unbumped=() possible_copies=()
  checked=0
  for name in "${!shipped[@]}"; do
    changelog_fragments::in_mode "$name"
    case $? in
      0) ;;
      1) continue ;;
      *) exit 2 ;;
    esac
    checked=$((checked + 1))
    if [[ -n "${covered[$name]:-}" ]]; then
      [[ -n "${bumped[$name]:-}" ]] || unbumped["$name"]=1
      continue
    fi
    root="plugins/$name"
    ! _cf_root "$name" || root="$_CF_ROOT"
    if [[ -n "$dependabot" ]]; then
      echo "Dependabot-only change to $root/: scripts/dependabot-fragments.sh writes its fragment after the merge."
      continue
    fi
    if [[ -n "$standards_sync" ]]; then
      echo "Standards-sync-only change to $root/: managed copies of melodic-software/standards ride the plugin's next release."
      continue
    fi
    echo "MISSING FRAGMENT: this change set changes files under $root/ but adds or edits no fragment under .changes/$name/." >&2
    findings=$((findings + 1))
    if [[ "${CHANGELOG_PR_AUTHOR:-}" == 'dependabot[bot]' ]]; then
      if [[ -n "${CF_BOT_BLOCKER:-}" ]]; then
        echo "  Dependabot opened this pull request, but it is not Dependabot's alone ($CF_BOT_BLOCKER)." >&2
        echo "  Do not add a fragment: the dependency lane refuses a Dependabot head carrying a commit that is neither Dependabot's, its verified pin sync, nor a verified lanes dependency-manifest sync. Comment '@dependabot recreate' to drop a base merge or a hand-added commit, then scripts/dependabot-fragments.sh writes the fragment after the merge." >&2
      else
        echo "  Dependabot opened this pull request, but its commits could not be checked: the git or GitHub API lookup failed." >&2
        echo "  Do not add a fragment: re-run this job once the GitHub API answers, then scripts/dependabot-fragments.sh writes the fragment after the merge." >&2
      fi
      continue
    fi
    echo "  Run scripts/new-changelog-fragment.sh $name <major|minor|patch|none> and describe the change; use none, with a reason, when it needs no release. A changed copy that scripts/sync-shared-copies.sh writes always needs a release (major, minor or patch)." >&2
  done
  find_possible_copies
  for path in ${added_fragments[@]+"${added_fragments[@]}"}; do
    rest="${path#.changes/}"
    name="${rest%%/*}"
    [[ -n "${possible_copies[$name]:-}" ]] || continue
    ! fragment_releases "$path" || unset 'possible_copies[$name]'
  done
  if ((${#possible_copies[@]})); then
    if ! registries_match_own; then
      echo "$self: $PWD does not register the same shared copies as the repository this script runs from, so its changed copies cannot be checked from here. Run scripts/check-changelog-fragments.sh --check-required $base from inside $PWD, without CHECK_DATA_ROOT." >&2
      exit 2
    fi
    if ! manifest="$(bash "$SCRIPT_DIR/sync-shared-copies.sh" --print-manifest)"; then
      echo "$self: 'sync-shared-copies.sh --print-manifest' failed; fix the error above. Refusing to pass without checking the shared copies." >&2
      exit 2
    fi
    while IFS=$'\t' read -r kind path; do
      [[ "$kind" == copy && -n "${changed[$path]:-}" ]] || continue
      name="${path#plugins/}"
      name="${name%%/*}"
      [[ -n "${possible_copies[$name]:-}" ]] || continue
      unset 'possible_copies[$name]'
      findings=$((findings + 1))
      echo "UNRELEASED SHARED COPY: this change set changes $path, a copy of a shared file, but adds no fragment under .changes/$name/ that releases it. Users get a changed copy only when its plugin has a release." >&2
      echo "  Run scripts/new-changelog-fragment.sh $name patch and describe the change. A fragment with bump: none, or an edit to a fragment that $base already has, does not count." >&2
    done <<<"$manifest"
  fi
  if ((findings > 0)); then
    gate_entry::finish 1
  fi
  echo "Every fragment-mode plugin this change set changes ($checked) has a fragment, and no added fragment path exists at $base."
  gate_entry::finish 0
fi

findings=0
while IFS= read -r -d '' status && IFS= read -r -d '' path; do
  if ! base_blob="$(git ls-tree "$base" -- "$path")" || ! cut_blob="$(git ls-tree "$merge_base" -- "$path")"; then
    echo "$self: 'git ls-tree' failed reading $path; refusing to pass without checking." >&2
    exit 2
  fi
  [[ "$base_blob" != "$cut_blob" ]] || continue
  case "$path" in
    .changes/*/*)
      if [[ -n "$base_blob" ]]; then
        echo "EDITED FRAGMENT: $path changed on $base after this release consumed it; rebuild the release from $base." >&2
      else
        echo "REMOVED FRAGMENT: $path was removed on $base after this release consumed it; rebuild the release from $base." >&2
      fi
      ;;
    *) echo "CHANGED ON BASE: $path changed on $base after this release was cut; rebuild the release from $base." >&2 ;;
  esac
  findings=$((findings + 1))
done <"$status_file"
if ((findings > 0)); then
  gate_entry::finish 1
fi
echo "No file this release changes for the ${#bumped[@]} plugin(s) it bumps has changed on $base since it was cut ($merge_base)."
gate_entry::finish 0
