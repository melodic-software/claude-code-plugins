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

_cf_convention() {
  local rest
  case "$1" in
    docs/contracts/*/* | docs/conventions/*/*) ;;
    *) return 1 ;;
  esac
  rest="${1#docs/*/}"
  _CF_NAME="${rest%%/*}"
  _cf_root "$_CF_NAME" && [[ "$_CF_ROOT" == "${1%"$rest"}$_CF_NAME" ]]
}

changelog_fragments::convention_of() {
  _cf_convention "$1" || return 1
  printf '%s\n' "$_CF_NAME"
}

changelog_fragments::newest_version() {
  awk '{ sub(/\r$/, "") } match($0, /^##[ \t]+\[?[0-9]+(\.[0-9]+)+/) { v = substr($0, 1, RLENGTH); sub(/^##[ \t]+\[?/, "", v); print v; exit }' "$1"
}

_cf_manifest_version() { git show "$1:$2" 2>/dev/null | jq -r '.version // empty' 2>/dev/null; }
_cf_manifest_sans_version() { git show "$1:$2" 2>/dev/null | jq -cS 'del(.version)' 2>/dev/null; }

# shellcheck disable=SC2016 # jq variables, not shell ones
_CF_COMPARE_JQ='
  def fallback: error("fallback");
  def canon:
    if type == "object" then to_entries | sort_by(.key) | map(.value |= canon) | from_entries
    elif type == "array" then map(canon)
    else . end;
  def manifest:
    if . == null then ["", ""]
    else fromjson
      | if type != "object" then fallback else . end
      | (.version // "") as $v
      | if ($v | type) != "string" or ($v | contains("\u0000")) then fallback else . end
      | [($v | sub("\n+$"; "")), (del(.version) | canon | tojson)]
    end;
  reduce inputs as $l ({need: 0, buf: "", docs: []};
    if ($l | contains("�")) then fallback
    elif .need > 0 then
      .buf += $l + "\n"
      | .need -= (($l | utf8bytelength) + 1)
      | if .need < 0 then fallback
        elif .need == 0 then .docs += [.buf[:-1]] | .buf = ""
        else . end
    elif ($l | test("^[0-9a-f]+ blob [0-9]+$")) then .need = (($l | split(" ")[2] | tonumber) + 1)
    elif ($l | endswith(" missing")) then .docs += [null]
    else fallback end)
  | if .need != 0 or (.docs | length) != 2 * $n then fallback else .docs end
  | . as $docs
  | (range(0; $n) as $i
      | ($docs[2 * $i] | manifest) as $a | ($docs[2 * $i + 1] | manifest) as $b
      | "\($a[0] != $b[0]) \($a[1] != $b[1])"),
    "ok"
'

# shellcheck disable=SC2034 # CF_* are read by the sourcing script
changelog_fragments::compare_newest() {
  local _cf_from="$1" _cf_to="$2" _cf_path _cf_input="" _cf_out _cf_moved _cf_reshaped
  local -a _cf_manifests=()
  shift 2
  declare -gA CF_MOVED=() CF_RESHAPED=()
  for _cf_path; do
    if [[ "$_cf_path" == */plugin.json ]]; then
      _cf_manifests+=("$_cf_path")
      _cf_input+="$_cf_from:$_cf_path"$'\n'"$_cf_to:$_cf_path"$'\n'
    elif [[ "$(git show "$_cf_from:$_cf_path" 2>/dev/null | changelog_fragments::newest_version -)" != "$(git show "$_cf_to:$_cf_path" 2>/dev/null | changelog_fragments::newest_version -)" ]]; then
      CF_MOVED["$_cf_path"]=1
    fi
  done
  ((${#_cf_manifests[@]})) || return 0
  if [[ "${_cf_manifests[*]}" != *$'\n'* ]] &&
    _cf_out="$(git cat-file --batch <<<"${_cf_input%$'\n'}" 2>/dev/null | jq -nrR --argjson n "${#_cf_manifests[@]}" "$_CF_COMPARE_JQ" 2>/dev/null)" &&
    _cf_out="${_cf_out//$'\r'/}" &&
    [[ "$_cf_out" == *$'\n'ok ]]; then
    for _cf_path in "${_cf_manifests[@]}"; do
      read -r _cf_moved _cf_reshaped
      [[ "$_cf_moved" == false ]] || CF_MOVED["$_cf_path"]=1
      [[ "$_cf_reshaped" == false ]] || CF_RESHAPED["$_cf_path"]=1
    done <<<"$_cf_out"
    return 0
  fi
  for _cf_path in "${_cf_manifests[@]}"; do
    [[ "$(_cf_manifest_version "$_cf_from" "$_cf_path")" == "$(_cf_manifest_version "$_cf_to" "$_cf_path")" ]] || CF_MOVED["$_cf_path"]=1
    [[ "$(_cf_manifest_sans_version "$_cf_from" "$_cf_path")" == "$(_cf_manifest_sans_version "$_cf_to" "$_cf_path")" ]] || CF_RESHAPED["$_cf_path"]=1
  done
}

# shellcheck disable=SC2034 # CF_* are read by the sourcing script
changelog_fragments::existing_at() {
  local _cf_ref="$1" _cf_path _cf_input="" _cf_out _cf_i _cf_framed
  local -a _cf_asked _cf_lines
  shift
  declare -gA CF_EXISTS=()
  (($#)) || return 0
  _cf_asked=("$@")
  for _cf_path; do _cf_input+="$_cf_ref:$_cf_path"$'\n'; done
  if [[ "${_cf_asked[*]}" != *$'\n'* ]] && _cf_out="$(git cat-file --batch-check <<<"${_cf_input%$'\n'}" 2>/dev/null)"; then
    mapfile -t _cf_lines <<<"$_cf_out"
    _cf_framed=$((${#_cf_lines[@]} == $#))
    for _cf_i in "${!_cf_lines[@]}"; do
      ((_cf_framed)) || break
      if [[ "${_cf_lines[_cf_i]}" =~ ^[0-9a-f]+\ [a-z]+\ [0-9]+$ ]]; then
        CF_EXISTS["${_cf_asked[_cf_i]}"]=1
      elif [[ "${_cf_lines[_cf_i]}" != "$_cf_ref:${_cf_asked[_cf_i]} missing" ]]; then
        _cf_framed=0
      fi
    done
    ((! _cf_framed)) || return 0
    CF_EXISTS=()
  fi
  for _cf_path; do
    ! git cat-file -e "$_cf_ref:$_cf_path" 2>/dev/null || CF_EXISTS["$_cf_path"]=1
  done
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
      [[ -n "${_cf_dashes[_cf_k]:-}" ]] || continue
      changelog_fragments::em_dash_purged "${_cf_roots[_cf_k]}"
      case $? in
        0) ;;
        1) continue ;;
        *) return 2 ;;
      esac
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

_cf_is_dependency_manifest_path() {
  local path="$1" base
  [[ -n "$path" && "$path" != *$'\n'* ]] || return 1
  case "$path" in
    .[Gg][Ii][Tt][Hh][Uu][Bb] | .[Gg][Ii][Tt][Hh][Uu][Bb]/* | \
      .[Gg][Ii][Tt] | .[Gg][Ii][Tt]/* | \
      .[Cc][Ll][Aa][Uu][Dd][Ee] | .[Cc][Ll][Aa][Uu][Dd][Ee]/* | \
      .[Gg][Ii][Tt][Hh][Oo][Oo][Kk][Ss] | .[Gg][Ii][Tt][Hh][Oo][Oo][Kk][Ss]/*)
      return 1
      ;;
    */*) base="${path##*/}" ;;
    *) base="$path" ;;
  esac
  case "$base" in
    package.json | package-lock.json | npm-shrinkwrap.json | yarn.lock | pnpm-lock.yaml | \
      pyproject.toml | uv.lock | Pipfile | Pipfile.lock | poetry.lock | pdm.lock | \
      requirements*.in | requirements*.txt)
      return 0
      ;;
    *) return 1 ;;
  esac
}

_cf_commit_only_dependency_manifests() {
  local sha="$1" tmp meta path old_mode new_mode status extra count=0 rc=0
  tmp="$(mktemp)" || return 1
  if ! git diff-tree --no-commit-id --raw --no-renames -r -z "$sha" >"$tmp" 2>/dev/null; then
    rm -f "$tmp"
    return 1
  fi
  while IFS= read -r -d '' meta; do
    if ! IFS= read -r -d '' path; then
      rc=1
      break
    fi
    IFS=' ' read -r old_mode new_mode _ _ status extra <<<"${meta#:}"
    if [[ "$meta" != :* || "$old_mode" != 100644 || "$new_mode" != 100644 || "$status" != M || -n "$extra" ]] ||
      ! _cf_is_dependency_manifest_path "$path"; then
      rc=1
      break
    fi
    count=$((count + 1))
  done <"$tmp"
  rm -f "$tmp"
  ((rc == 0 && count > 0))
}

changelog_fragments::dependabot_only() {
  local dependabot_email='49699333+dependabot[bot]@users.noreply.github.com'           # magic-id: allow GitHub platform dependabot[bot] noreply address (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)
  local lanes_email='337595936+melodic-automation-lanes[bot]@users.noreply.github.com' # magic-id: allow melodic-automation-lanes[bot] noreply address (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)
  changelog_fragments::bot_only "$1" 'dependabot[bot]' "$dependabot_email" \
    'melodic-automation-lanes[bot]' "$lanes_email" 'pr-unblock/review-dependency' 'manifests'
}

changelog_fragments::standards_sync_only() {
  local sync_email='300666570+melodic-standards-sync[bot]@users.noreply.github.com' # magic-id: allow melodic-standards-sync[bot] noreply address (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)
  changelog_fragments::bot_only "$1" 'melodic-standards-sync[bot]' "$sync_email"
}

# shellcheck disable=SC2034 # CF_BOT_BLOCKER is read by the sourcing script
changelog_fragments::bot_only() {
  local base="$1" login="$2" email="$3" also="${4:-}" also_email="${5:-}" activity="${6:-}" also_manifests="${7:-}" tip=HEAD from commits sha parents an ae ce act verified has_primary=""
  [[ "${CHANGELOG_PR_AUTHOR:-}" == "$login" && -n "${GITHUB_REPOSITORY:-}" ]] || return 1
  CF_BOT_BLOCKER=""
  if [[ -n "${CHANGELOG_PR_HEAD:-}" ]]; then
    tip="$CHANGELOG_PR_HEAD"
  elif git rev-parse -q --verify 'HEAD^2' >/dev/null 2>&1 && git merge-base --is-ancestor 'HEAD^1' "$base" 2>/dev/null; then
    tip='HEAD^2'
  fi
  from="$(git merge-base "$base" "$tip" 2>/dev/null)" || return 1
  commits="$(git log --format='%H%x1f%P%x1f%an%x1f%ae%x1f%ce%x1f%(trailers:key=Lane-Activity,valueonly,separator=%x20)' "$from..$tip")" || return 1
  [[ -n "$commits" ]] || return 1
  # shellcheck source=/dev/null
  [[ -z "${RUNNER_TEMP:-}" ]] || ! . "${BASH_SOURCE[0]%/*}/../../.github/actions/log-api-budget/api-budget.bash" 2>/dev/null || api_budget_wrap_gh github-token
  while IFS=$'\x1f' read -r sha parents an ae ce act; do
    CF_BOT_BLOCKER="commit ${sha:0:12} by $an <$ae>"
    [[ "$ce" == 'noreply@github.com' && -n "$parents" && "$parents" != *" "* ]] || return 1
    if [[ "$an" == "$login" && "$ae" == "$email" ]]; then
      has_primary=1
    elif [[ -n "$also" && "$an" == "$also" && "$ae" == "$also_email" ]]; then
      [[ -n "$activity" && "$act" == "$activity" ]] ||
        { [[ "$also_manifests" == manifests ]] && _cf_commit_only_dependency_manifests "$sha"; } || return 1
    else
      return 1
    fi
    CF_BOT_BLOCKER=""
    verified="$(gh api "repos/$GITHUB_REPOSITORY/commits/$sha" --jq '.commit.verification.verified' 2>/dev/null)" || return 1
    CF_BOT_BLOCKER="commit ${sha:0:12} carries $an's name but no signature GitHub verified"
    [[ "$verified" == true ]] || return 1
  done <<<"$commits"
  if [[ -z "$has_primary" ]]; then
    CF_BOT_BLOCKER="no commit by $login <$email>"
    return 1
  fi
  CF_BOT_BLOCKER=""
}
