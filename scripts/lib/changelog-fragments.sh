# shellcheck shell=bash

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  printf 'scripts/lib/changelog-fragments.sh is sourced-only\n' >&2
  exit 2
fi

if ! declare -F read_list::into >/dev/null 2>&1; then
  # shellcheck source=read-list.sh
  . "${BASH_SOURCE[0]%/*}/read-list.sh"
fi

CF_LIST="${CF_LIST:-scripts/fragment-plugins.txt}"
CF_RELEASE_BRANCH="release/plugins"
CF_SECTIONS="Added Changed Deprecated Removed Fixed Security"
CF_EM_DASH_LIST="scripts/em-dash-purged-paths.txt"

declare -gA _CF_MODE=()
_CF_MODE_LOADED=""
declare -ga _CF_PURGED=()
_CF_PURGED_LOADED=""

changelog_fragments::in_mode() {
  local _cf_names=() _cf_name
  if [[ -z "$_CF_MODE_LOADED" ]]; then
    _CF_MODE_LOADED=1
    if [[ -f "$CF_LIST" ]]; then
      read_list::into _cf_names "$CF_LIST" --comments inline || return 2
      for _cf_name in ${_cf_names[@]+"${_cf_names[@]}"}; do
        _CF_MODE["$_cf_name"]=1
      done
    fi
  fi
  [[ -n "${_CF_MODE[$1]:-}" ]]
}

_cf_root() {
  if [[ -f "plugins/$1/.claude-plugin/plugin.json" ]]; then
    _CF_ROOT="plugins/$1"
  elif [[ -f "docs/contracts/$1/CHANGELOG.md" ]]; then
    _CF_ROOT="docs/contracts/$1"
  elif [[ -f "docs/conventions/$1/CHANGELOG.md" ]]; then
    _CF_ROOT="docs/conventions/$1"
  else
    return 1
  fi
}

changelog_fragments::root_of() {
  _cf_root "$1" || return 1
  printf '%s\n' "$_CF_ROOT"
}

changelog_fragments::convention_of() {
  local rest name
  case "$1" in
    docs/contracts/*/* | docs/conventions/*/*) ;;
    *) return 1 ;;
  esac
  rest="${1#docs/*/}"
  name="${rest%%/*}"
  [[ "$(changelog_fragments::root_of "$name")" == "${1%"$rest"}$name" ]] || return 1
  printf '%s\n' "$name"
}

changelog_fragments::newest_version() {
  awk '{ sub(/\r$/, "") } match($0, /^##[ \t]+\[?[0-9]+(\.[0-9]+)+/) { v = substr($0, 1, RLENGTH); sub(/^##[ \t]+\[?/, "", v); print v; exit }' "$1"
}

changelog_fragments::em_dash_purged() {
  local changelog="$1/CHANGELOG.md" glob
  if [[ -z "$_CF_PURGED_LOADED" ]]; then
    _CF_PURGED_LOADED=1
    if [[ -f "$CF_EM_DASH_LIST" ]]; then
      read_list::into _CF_PURGED "$CF_EM_DASH_LIST" --comments inline || return 2
    fi
  fi
  for glob in ${_CF_PURGED[@]+"${_CF_PURGED[@]}"}; do
    # shellcheck disable=SC2053  # unquoted on purpose: the entry is a glob
    if [[ "$changelog" == $glob && "${changelog//[^\/]/}" == "${glob//[^\/]/}" ]]; then
      return 0
    fi
  done
  return 1
}

changelog_fragments::em_dash_lines() {
  changelog_fragments::body "$1" | LC_ALL=C grep -F $'\xe2\x80\x94' || true
}

changelog_fragments::is_release_pr() {
  [[ "${CHANGELOG_HEAD_REF:-}" == "$CF_RELEASE_BRANCH" ]]
}

changelog_fragments::bump_of() {
  awk '
    { sub(/\r$/, "") }
    NR == 1 { if ($0 != "---") { err = "front matter must open with --- on line 1"; exit } next }
    $0 == "---" { closed = 1; exit }
    /^[ \t]*$/ { next }
    /^bump:/ {
      if (bump != "") { err = "front matter sets bump twice"; exit }
      bump = $0; sub(/^bump:[ \t]*/, "", bump); sub(/[ \t]+$/, "", bump)
      next
    }
    { err = "front matter has a key other than bump: " $0; exit }
    END {
      if (err == "" && NR == 0) err = "file is empty"
      if (err == "" && !closed) err = "front matter is not closed with ---"
      if (err == "" && bump !~ /^(major|minor|patch|none)$/) err = "bump must be major, minor, patch or none, not \"" bump "\""
      if (err != "") { print err; exit 1 }
      print bump
    }
  ' "$1"
}

changelog_fragments::body() {
  awk '{ sub(/\r$/, "") } fm == 2 { print; next } $0 == "---" { fm++ }' "$1"
}

changelog_fragments::validate() {
  changelog_fragments::validate_all "$1"
}

changelog_fragments::validate_all() {
  local -a _cf_paths=("$@") _cf_early=() _cf_roots=() _cf_args=() _cf_found=() _cf_dashes=() _cf_passed=()
  local _cf_path _cf_plugin _cf_rest _cf_name _cf_out _cf_rec _cf_k
  CF_INVALID=0
  for _cf_k in "${!_cf_paths[@]}"; do
    _cf_path="${_cf_paths[_cf_k]}"
    _cf_rest="${_cf_path#.changes/}"
    _cf_plugin="${_cf_rest%%/*}"
    _cf_name="${_cf_rest#*/}"
    if [[ "$_cf_path" != .changes/* || "$_cf_rest" != "$_cf_plugin/"* || "$_cf_name" == */* ]]; then
      _cf_early[_cf_k]="MISPLACED FRAGMENT: $_cf_path is not .changes/<plugin>/<name>.md."
    elif [[ ! "$_cf_name" =~ ^[a-z0-9][a-z0-9._-]*-[0-9a-f]{8}\.md$ ]]; then
      _cf_early[_cf_k]="FRAGMENT NAME: $_cf_path is not named <branch-slug>-<8 hex>.md; create fragments with scripts/new-changelog-fragment.sh."
    elif ! _cf_root "$_cf_plugin"; then
      _cf_early[_cf_k]="UNKNOWN PLUGIN: $_cf_path names '$_cf_plugin', which has no plugins/$_cf_plugin/.claude-plugin/plugin.json and no docs/contracts/$_cf_plugin/CHANGELOG.md or docs/conventions/$_cf_plugin/CHANGELOG.md."
    else
      _cf_roots[_cf_k]="$_CF_ROOT"
      [[ ! -s "$_cf_path" ]] || _cf_args+=("k=$_cf_k" "$_cf_path")
    fi
  done
  if ((${#_cf_args[@]})); then
    _cf_out="$(LC_ALL=C awk -v known="$CF_SECTIONS" '
      function emit(code, msg) { printf "%d\t%s\t%s\n", ck, code, msg }
      function finish(   i, q, c, rest, nprob) {
        if (ck == "") return
        if (err == "" && !closed) err = "front matter is not closed with ---"
        if (err == "" && bump !~ /^(major|minor|patch|none)$/) err = "bump must be major, minor, patch or none, not \"" bump "\""
        if (err != "") { emit("m", "FRAGMENT FRONT MATTER: " cpath ": " err "."); return }
        if (bump == "none") {
          if (!nonblank) emit("m", "FRAGMENT BODY: " cpath " has bump: none and no line saying why no release is needed.")
          else emit("p", "")
          return
        }
        nprob = probs
        if (sections == 0) prob[++nprob] = "no ### section"
        for (i = 1; i <= sections; i++) if (!(order[i] in filled)) prob[++nprob] = "section \"### " order[i] "\" is empty"
        # An unclosed <!--, even inside a code span, hides every CHANGELOG line after it from the parity checks.
        rest = all
        while ((q = index(rest, "<!--")) > 0) {
          rest = substr(rest, q + 4)
          if ((c = index(rest, "-->")) == 0) { prob[++nprob] = "<!-- is never closed with -->"; break }
          rest = substr(rest, c + 3)
        }
        if (nprob) {
          for (i = 1; i <= nprob; i++) emit("m", "FRAGMENT BODY: " cpath ": " prob[i] ".")
          return
        }
        emit("p", "")
        for (i = 1; i <= ndash; i++) emit("e", "FRAGMENT EM DASH: " cpath ": " dash[i])
      }
      BEGIN { n = split(known, kn, " "); for (i = 1; i <= n; i++) ok[kn[i]] = 1; ck = "" }
      FNR == 1 {
        finish()
        ck = k; cpath = FILENAME
        st = "fm"; err = ""; bump = ""; closed = 0; nonblank = 0; cur = ""; all = ""
        sections = 0; probs = 0; ndash = 0
        split("", seen); split("", order); split("", filled); split("", prob); split("", dash)
      }
      { sub(/\r$/, "") }
      st == "skip" { next }
      st == "fm" {
        if (FNR == 1) {
          if ($0 != "---") { err = "front matter must open with --- on line 1"; st = "skip" }
          next
        }
        if ($0 == "---") { closed = 1; st = "body"; next }
        if ($0 ~ /^[ \t]*$/) next
        if ($0 ~ /^bump:/) {
          if (bump != "") { err = "front matter sets bump twice"; st = "skip"; next }
          bump = $0; sub(/^bump:[ \t]*/, "", bump); sub(/[ \t]+$/, "", bump)
          next
        }
        err = "front matter has a key other than bump: " $0; st = "skip"
        next
      }
      {
        if ($0 ~ /[^[:space:]]/) nonblank = 1
        if (index($0, "\342\200\224")) dash[++ndash] = $0
        all = all $0 "\n"
        if ($0 ~ /^###[ \t]/) {
          cur = $0; sub(/^###[ \t]+/, "", cur); sub(/[ \t]+$/, "", cur)
          if (!(cur in ok)) prob[++probs] = "unknown section \"### " cur "\" (use " known ")"
          if (!(cur in seen)) order[++sections] = cur
          seen[cur] = 1
        } else if ($0 ~ /^##?[ \t]/) {
          prob[++probs] = "a # or ## heading would break the CHANGELOG structure: " $0
        } else if ($0 ~ /[^ \t]/) {
          if (cur == "") prob[++probs] = "text before the first ### section: " $0
          else filled[cur] = 1
        }
      }
      END { finish() }
    ' "${_cf_args[@]}")" || return 2
  fi
  while IFS= read -r _cf_rec; do
    [[ -n "$_cf_rec" ]] || continue
    _cf_k="${_cf_rec%%$'\t'*}"
    _cf_rec="${_cf_rec#*$'\t'}"
    case "${_cf_rec%%$'\t'*}" in
      m) _cf_found[_cf_k]+="${_cf_rec#*$'\t'}"$'\n' ;;
      e) _cf_dashes[_cf_k]+="${_cf_rec#*$'\t'}"$'\n' ;;
      *) _cf_passed[_cf_k]=1 ;;
    esac
  done <<<"${_cf_out:-}"
  for _cf_k in "${!_cf_paths[@]}"; do
    _cf_path="${_cf_paths[_cf_k]}"
    if [[ -n "${_cf_early[_cf_k]:-}" ]]; then
      printf '%s\n' "${_cf_early[_cf_k]}" >&2
      CF_INVALID=$((CF_INVALID + 1))
      continue
    fi
    _cf_rest="${_cf_path#.changes/}"
    _cf_plugin="${_cf_rest%%/*}"
    changelog_fragments::in_mode "$_cf_plugin"
    case $? in
      0) ;;
      1)
        echo "NOT IN FRAGMENT MODE: $_cf_path is for '$_cf_plugin', which $CF_LIST does not list; bump its plugin.json and CHANGELOG.md in the pull request instead." >&2
        CF_INVALID=$((CF_INVALID + 1))
        continue
        ;;
      *) return 2 ;;
    esac
    if [[ ! -s "$_cf_path" ]]; then
      echo "FRAGMENT FRONT MATTER: $_cf_path: file is empty." >&2
    elif [[ -n "${_cf_found[_cf_k]:-}" ]]; then
      printf '%s' "${_cf_found[_cf_k]}" >&2
    elif [[ -z "${_cf_passed[_cf_k]:-}" ]]; then
      return 2
    else
      changelog_fragments::em_dash_purged "${_cf_roots[_cf_k]}"
      case $? in
        0) ;;
        1) continue ;;
        *) return 2 ;;
      esac
      [[ -n "${_cf_dashes[_cf_k]:-}" ]] || continue
      printf '%s' "${_cf_dashes[_cf_k]}" >&2
      echo "  ${_cf_roots[_cf_k]}/CHANGELOG.md is listed in $CF_EM_DASH_LIST and the release copies this text into it; replace each em dash, in code too, with a comma, colon, parentheses or a new sentence." >&2
    fi
    CF_INVALID=$((CF_INVALID + 1))
  done
  ((CF_INVALID == 0)) || return 1
}

changelog_fragments::bump_delivered() {
  local base="$1" plugin="$2" base_version="$3" head_version="$4" added path
  [[ "$head_version" == "$base_version" ]] || return 0
  changelog_fragments::in_mode "$plugin" || return
  if ! added="$(git diff --name-only --no-renames --diff-filter=A "$base" -- ".changes/$plugin/")"; then
    echo "changelog-fragments: git diff against $base failed for .changes/$plugin/" >&2
    return 2
  fi
  while IFS= read -r path; do
    [[ -n "$path" && -f "$path" ]] || continue
    if [[ "$(changelog_fragments::bump_of "$path" 2>/dev/null)" =~ ^(major|minor|patch)$ ]]; then
      return 0
    fi
  done <<<"$added"
  return 1
}

changelog_fragments::dependabot_only() {
  changelog_fragments::bot_only "$1" 'dependabot[bot]' '49699333+dependabot[bot]@users.noreply.github.com'
}

changelog_fragments::standards_sync_only() {
  changelog_fragments::bot_only "$1" 'melodic-standards-sync[bot]' '300666570+melodic-standards-sync[bot]@users.noreply.github.com'
}

# shellcheck disable=SC2034 # CF_BOT_BLOCKER is read by the sourcing script
changelog_fragments::bot_only() {
  local base="$1" login="$2" email="$3" tip=HEAD from commits sha an ae ce verified
  [[ "${CHANGELOG_PR_AUTHOR:-}" == "$login" && -n "${GITHUB_REPOSITORY:-}" ]] || return 1
  CF_BOT_BLOCKER=""
  if [[ -n "${CHANGELOG_PR_HEAD:-}" ]]; then
    tip="$CHANGELOG_PR_HEAD"
  elif git rev-parse -q --verify 'HEAD^2' >/dev/null 2>&1 && git merge-base --is-ancestor 'HEAD^1' "$base" 2>/dev/null; then
    tip='HEAD^2'
  fi
  from="$(git merge-base "$base" "$tip" 2>/dev/null)" || return 1
  commits="$(git log --format='%H%x09%an%x09%ae%x09%ce' "$from..$tip")" || return 1
  [[ -n "$commits" ]] || return 1
  # shellcheck source=/dev/null
  [[ -z "${RUNNER_TEMP:-}" ]] || ! . "${BASH_SOURCE[0]%/*}/../../.github/actions/log-api-budget/api-budget.bash" 2>/dev/null || api_budget_wrap_gh github-token
  while IFS=$'\t' read -r sha an ae ce; do
    CF_BOT_BLOCKER="commit ${sha:0:12} by $an <$ae>"
    [[ "$ce" == 'noreply@github.com' && "$an" == "$login" && "$ae" == "$email" ]] || return 1
    CF_BOT_BLOCKER=""
    verified="$(gh api "repos/$GITHUB_REPOSITORY/commits/$sha" --jq '.commit.verification.verified' 2>/dev/null)" || return 1
    CF_BOT_BLOCKER="commit ${sha:0:12} carries $login's name but no signature GitHub verified"
    [[ "$verified" == true ]] || return 1
  done <<<"$commits"
  CF_BOT_BLOCKER=""
}
