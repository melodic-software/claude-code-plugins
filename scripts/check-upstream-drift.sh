#!/usr/bin/env bash
set -uo pipefail
# shellcheck source=/dev/null
[[ -z "${RUNNER_TEMP:-}" ]] || ! . "${BASH_SOURCE[0]%/*}/../.github/actions/log-api-budget/api-budget.bash" 2>/dev/null || api_budget_wrap_gh github-token
export LC_ALL=C

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
ROOT="$(cd "$SCRIPT_DIR/.." && pwd)" || exit 2
SELF="check-upstream-drift"

usage() {
  printf 'usage: %s [--report | --links] [--page <file>]... | --help\n' "${0##*/}"
}

bad_usage() {
  usage >&2
  exit 2
}

die() {
  printf '%s: %s\n' "$SELF" "$*" >&2
  exit 2
}

MODE=default
PAGES=()
while (($# > 0)); do
  case "$1" in
    --help | -h)
      usage
      exit 0
      ;;
    --report | --links)
      [[ "$MODE" == default ]] || bad_usage
      MODE="${1#--}"
      ;;
    --page)
      (($# >= 2)) || bad_usage
      PAGES+=("$2")
      shift
      ;;
    *) bad_usage ;;
  esac
  shift
done

command -v jq >/dev/null 2>&1 || die "jq is required"
FIXTURE="${UPSTREAM_DRIFT_FIXTURE_DIR:-}"
if [[ -z "$FIXTURE" ]]; then
  type -P gh >/dev/null 2>&1 || die "gh is required (or set UPSTREAM_DRIFT_FIXTURE_DIR)"
fi

SHA_RE='^([0-9a-f]{40}|[0-9a-f]{64})$'
MARKER_PREFIX='**Last audited upstream state:**'
# The backticks below are literal marker text, not command substitutions.
# shellcheck disable=SC2016
STRICT_RE='^\*\*Last audited upstream state:\*\* `([A-Za-z0-9_.-]+)/([A-Za-z0-9_.-]+)@([0-9a-f]{40})`(.*)$'
# shellcheck disable=SC2016
NEAR_RE='`[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+@[0-9A-Fa-f]+`'
# shellcheck disable=SC2016
UNDER_RE='^ under `([^`]+)/`( .*)?$'
URL_RE="https://github\\.com/[^]()<>[:space:]\`\"'|[]+"

P_OWNER="" P_REPO="" P_PIN="" P_SCOPE=""
L_LINE=() L_PATH=() L_REF=() L_MAP=() L_FORM=() L_URL=()

lower() { printf '%s' "${1,,}"; }

url_decode() {
  local s="${1//+/ }"
  printf '%b' "${s//%/\\x}"
}

parse_marker() {
  local line rest
  line="$(grep -m1 -F -- "$MARKER_PREFIX" "$1")" || return 1
  if [[ "$line" != "$MARKER_PREFIX"* ]]; then
    [[ "$line" =~ $NEAR_RE ]] && return 2
    return 1
  fi
  if [[ "$line" =~ $STRICT_RE ]]; then
    P_OWNER="${BASH_REMATCH[1]}"
    P_REPO="${BASH_REMATCH[2]}"
    P_PIN="${BASH_REMATCH[3]}"
    rest="${BASH_REMATCH[4]}"
    P_SCOPE=""
    if [[ "$rest" =~ ^\ under([[:space:]\`]|$) ]]; then
      [[ "$rest" =~ $UNDER_RE ]] || return 2
      P_SCOPE="${BASH_REMATCH[1]}"
      [[ "$P_SCOPE" != /* && "$P_SCOPE" != *//* ]] || return 2
    fi
    return 0
  fi
  [[ "$line" =~ $NEAR_RE ]] && return 2
  return 1
}

add_link() {
  local n="$1" map="$2" url="$3" rest owner repo kind ref path
  url="${url%%#*}"
  url="${url%%\?*}"
  while [[ "$url" == *[.,\;:] ]]; do url="${url%?}"; done
  rest="${url#https://github.com/}"
  owner="${rest%%/*}"
  rest="${rest#*/}"
  repo="${rest%%/*}"
  [[ "$(lower "$owner/$repo")" == "$(lower "$P_OWNER/$P_REPO")" ]] || return 0
  [[ "$rest" == */* ]] || return 0
  rest="${rest#*/}"
  kind="${rest%%/*}"
  [[ "$kind" == tree || "$kind" == blob ]] || return 0
  L_LINE+=("$n")
  L_MAP+=("$map")
  L_URL+=("$url")
  rest="${rest#"$kind"}"
  rest="${rest#/}"
  ref="${rest%%/*}"
  path="${rest#*/}"
  path="${path%/}"
  if [[ -z "$ref" || "$rest" != */* || -z "$path" ]]; then
    L_FORM+=(bad-form)
    L_REF+=("$ref")
    L_PATH+=("")
    return 0
  fi
  L_FORM+=(ok)
  L_REF+=("$ref")
  L_PATH+=("$(url_decode "$path")")
}

parse_links() {
  local n=0 in_map=0 line
  L_LINE=() L_PATH=() L_REF=() L_MAP=() L_FORM=() L_URL=()
  while IFS= read -r line || [[ -n "$line" ]]; do
    n=$((n + 1))
    if [[ "$line" =~ ^##?[[:space:]] ]]; then
      if [[ "$line" =~ ^##[[:space:]]+Map[[:space:]]*$ ]]; then in_map=1; else in_map=0; fi
    fi
    while [[ "$line" =~ $URL_RE ]]; do
      add_link "$n" "$in_map" "${BASH_REMATCH[0]}"
      line="${line#*"${BASH_REMATCH[0]}"}"
    done
  done <"$1"
}

declare -A HEADS=() TREES=() FIXTURE_FILES=() ANON=()
OUT_SHA=""
OUT_TREE=""
OUT_API=""
API_STATUS=""
PAGE_UNREACH=""

api() {
  local o="$1" url="$2"
  API_STATUS=""
  OUT_API="$(gh api "$url" 2>/dev/null)" && return 0
  API_STATUS="$(jq -r '.status // empty' <<<"$OUT_API" 2>/dev/null)"
  jq -e '.message // "" | test("IP allow list")' <<<"$OUT_API" >/dev/null 2>&1 || return 1
  ANON[$o]=1
  printf '%s: %s: IP allow list refused the token; reading anonymously over git\n' "$SELF" "$o" >&2
  return 6
}

GIT_BASE="${UPSTREAM_DRIFT_GIT_BASE:-https://github.com}"
GIT_TMP=""
trap '[[ -z "$GIT_TMP" ]] || rm -rf "$GIT_TMP"' EXIT
anon_git() {
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_TERMINAL_PROMPT=0 GIT_NO_LAZY_FETCH=1 timeout 300 git "$@"
}

anon_unreach() {
  local line
  line="$(grep -v '^warning:' "$1" | grep -v '^[[:space:]]*$' | tail -n 1)"
  PAGE_UNREACH="git: ${line:-no error text}"
}

ANON_REPO=""
anon_repo() {
  command -v git >/dev/null 2>&1 || die "git is required to read $1/$2 anonymously"
  if [[ -z "$GIT_TMP" ]]; then
    GIT_TMP="$(mktemp -d)" || die "cannot create a temporary directory"
  fi
  ANON_REPO="$GIT_TMP/$1__$2.git"
  [[ -d "$ANON_REPO" ]] || anon_git init -q --bare "$ANON_REPO" 2>"$GIT_TMP/err" ||
    die "git init failed: $(cat "$GIT_TMP/err")"
}

declare -A FETCHED=()
anon_fetch() {
  local key="$1/$2@$3"
  anon_repo "$1" "$2"
  [[ -z "${FETCHED[$key]:-}" ]] || return 0
  if anon_git -C "$ANON_REPO" fetch -q --no-tags --depth=1 --filter=blob:none "$GIT_BASE/$1/$2.git" "$3" 2>"$GIT_TMP/err"; then
    FETCHED[$key]=1
    return 0
  fi
  grep -q 'not our ref' "$GIT_TMP/err" && return 1
  anon_unreach "$GIT_TMP/err"
  return 5
}

anon_head() {
  local out
  anon_repo "$1" "$2"
  if out="$(anon_git -C "$ANON_REPO" ls-remote "$GIT_BASE/$1/$2.git" HEAD 2>"$GIT_TMP/err")"; then
    OUT_SHA="${out%%[[:space:]]*}"
    return 0
  fi
  anon_unreach "$GIT_TMP/err"
  return 5
}

anon_tree() {
  anon_fetch "$1" "$2" "$3"
  case $? in
    0) ;;
    1) die "$1/$2@$3 is not a commit upstream" ;;
    *) return 5 ;;
  esac
  OUT_TREE="$(anon_git -C "$ANON_REPO" ls-tree -r -z --full-tree "$3" |
    awk -v RS='\0' '
      { i = index($0, "\t"); split(substr($0, 1, i - 1), m, " "); p = substr($0, i + 1); gsub(/[[:cntrl:]]/, "\001", p) }
      m[2] == "blob" || m[2] == "commit" { print m[2] " " m[3] " " p }')" ||
    die "git ls-tree $1/$2@$3 failed"
  ! grep -q '[[:cntrl:]]' <<<"$OUT_TREE" || die "$1/$2@${3:0:12}: a tree path holds a control character"
}

declare -A GIT=() REST=()
use_git() {
  local repo_key="$1/$2"
  [[ -n "${ANON[$1]:-}" || -n "${GIT[$repo_key]:-}" ]]
}
git_to_rest() {
  local repo_key="$1/$2"
  [[ -z "${ANON[$1]:-}" ]] || return 1
  unset "GIT[$repo_key]"
  REST[$repo_key]=1
  PAGE_UNREACH=""
}

check_tree_lines() {
  local line path
  while IFS= read -r line; do
    [[ -z "$line" ]] && continue
    [[ "$line" == truncated ]] && die "$2: tree read was truncated; no verdict"
    [[ "$line" =~ ^([0-9a-f]{40}|[0-9a-f]{64})\ (.+)$ ]] || die "$2: malformed tree line: $(printf '%q' "$line")"
    path="${BASH_REMATCH[2]}"
    [[ "$path" =~ [[:cntrl:]] ]] && die "$2: tree path holds a control character: $(printf '%q' "$path")"
  done <<<"$1"
}

head_sha() {
  local key="$1/$2" sha
  if [[ -n "${HEADS[$key]:-}" ]]; then
    OUT_SHA="${HEADS[$key]}"
    return 0
  fi
  if [[ -n "$FIXTURE" ]]; then
    [[ -f "$FIXTURE/$1__$2/HEAD" ]] || die "fixture missing: $FIXTURE/$1__$2/HEAD"
    sha="$(tr -d '[:space:]' <"$FIXTURE/$1__$2/HEAD")"
  else
    local rc=6
    use_git "$1" "$2" || {
      api "$1" "repos/$1/$2/commits/HEAD"
      rc=$?
    }
    case $rc in
      0) sha="$(jq -r '.sha // empty' <<<"$OUT_API")" ;;
      6)
        if anon_head "$1" "$2"; then
          sha="$OUT_SHA"
        elif git_to_rest "$1" "$2"; then
          head_sha "$1" "$2"
          return
        else
          OUT_SHA=""
          return 0
        fi
        ;;
      *) die "gh api repos/$1/$2/commits/HEAD failed${API_STATUS:+ (HTTP $API_STATUS)}" ;;
    esac
  fi
  [[ "$sha" =~ $SHA_RE ]] || die "$key: HEAD is not a commit SHA: $(printf '%q' "$sha")"
  HEADS[$key]="$sha"
  OUT_SHA="$sha"
}

filter_under() {
  local p="$2"
  [[ -z "$p" ]] && {
    printf '%s' "$1"
    return 0
  }
  awk -v p="$p" '{ q = substr($0, index($0, " ") + 1); if (q == p || index(q, p "/") == 1) print }' <<<"$1"
}

uri_path() {
  local s="$1" out="" c i
  for ((i = 0; i < ${#s}; i++)); do
    c="${s:i:1}"
    case "$c" in
      [A-Za-z0-9._~/-]) out+="$c" ;;
      *) out+="$(printf '%%%02X' "'$c")" ;;
    esac
  done
  printf '%s' "$out"
}

gh_tree() {
  local o="$1" r="$2" sha="$3" p="$4" rec="${5:-1}" url status
  url="repos/$o/$r/git/trees/$sha"
  [[ -n "$p" ]] && url+=":$(uri_path "$p")"
  ((rec)) && url+="?recursive=1"
  if ! api "$o" "$url"; then
    status="$API_STATUS"
    [[ -n "${ANON[$o]:-}" ]] && return 6
    case "$status" in
      404) return 3 ;;
      422) return 4 ;;
      *) die "gh api $url failed${status:+ (HTTP $status)}" ;;
    esac
  fi
  OUT_TREE="$(jq -r --arg pre "${p:+$p/}" '
    if .truncated then "truncated"
    elif any(.tree[]; .path | explode | any(. < 32 or . == 127)) then "control"
    else .tree[] | select(.type == "blob") | "\(.sha) \($pre)\(.path)" end' <<<"$OUT_API")" ||
    die "gh api $url returned unreadable JSON"
  [[ "$OUT_TREE" == truncated ]] && die "$o/$r@${sha:0:12}:$p: tree read was truncated; no verdict"
  [[ "$OUT_TREE" == control ]] && die "$o/$r@${sha:0:12}:$p: a tree path holds a control character"
  return 0
}

declare -A WHOLE=()
git_tree() {
  local o="$1" r="$2" sha="$3" p="$4" rec="${5:-1}" key="$1/$2@$3" out
  if [[ -z "${WHOLE[$key]+set}" ]]; then
    anon_tree "$o" "$r" "$sha" || return 5
    WHOLE[$key]="$OUT_TREE"
  fi
  out="$(awk -v p="$p" -v rec="$rec" '
    { t = $1; s = $2; q = substr($0, length(t) + length(s) + 3) }
    q == p { exact = 1; next }
    p != "" && index(q, p "/") != 1 { next }
    { under = 1 }
    t == "blob" && (rec || !index(substr(q, length(p) + (p != "") + 1), "/")) { print s " " q }
    END { if (!under) print (exact ? "notree" : "missing") }' <<<"${WHOLE[$key]}")"
  case "${out##*$'\n'}" in
    notree) return 4 ;;
    missing) return 3 ;;
    *) OUT_TREE="$out" ;;
  esac
}

read_tree() {
  if use_git "$1" "$2"; then git_tree "$@"; else gh_tree "$@"; fi
}

tree_list() {
  local o="$1" r="$2" sha="$3" p="$4" key="$1/$2@$3:$4" file rc dir
  if [[ -n "${TREES[$key]+set}" ]]; then
    OUT_TREE="${TREES[$key]}"
    return 0
  fi
  if [[ -n "$FIXTURE" ]]; then
    file="$FIXTURE/${o}__${r}/$sha.tree"
    if [[ -z "${FIXTURE_FILES[$file]+set}" ]]; then
      [[ -f "$file" ]] || die "fixture missing: $file"
      FIXTURE_FILES[$file]="$(cat "$file")"
      check_tree_lines "${FIXTURE_FILES[$file]}" "$o/$r@${sha:0:12}"
    fi
    OUT_TREE="$(filter_under "${FIXTURE_FILES[$file]}" "$p")"
  elif [[ -n "$P_SCOPE" && -n "$p" && "$p" != "$P_SCOPE" && "$p" == "$P_SCOPE"/* ]]; then
    tree_list "$o" "$r" "$sha" "$P_SCOPE"
    OUT_TREE="$(filter_under "$OUT_TREE" "$p")"
  else
    read_tree "$o" "$r" "$sha" "$p"
    rc=$?
    if ((rc == 4)); then
      dir=""
      [[ "$p" == */* ]] && dir="${p%/*}"
      read_tree "$o" "$r" "$sha" "$dir" 0
      rc=$?
      ((rc == 0)) && OUT_TREE="$(filter_under "$OUT_TREE" "$p")"
    fi
    if ((rc == 6)) || { ((rc == 5)) && git_to_rest "$o" "$r"; }; then
      tree_list "$o" "$r" "$sha" "$p"
      return 0
    fi
    ((rc == 0)) || OUT_TREE=""
  fi
  [[ -n "$PAGE_UNREACH" ]] || TREES[$key]="$OUT_TREE"
}

diff_trees() {
  awk '
    FNR == 1 { fileno++ }
    $0 == "" { next }
    {
      i = index($0, " "); s = substr($0, 1, i - 1); q = substr($0, i + 1)
      if (fileno == 1) pin[q] = s; else head[q] = s
    }
    END {
      for (q in head) {
        if (!(q in pin)) print q "\tA"
        else if (pin[q] != head[q]) print q "\tM"
      }
      for (q in pin) if (!(q in head)) print q "\tD"
    }' <(printf '%s\n' "$1") <(printf '%s\n' "$2") |
    sort | awk -F '\t' '{ print $2 " " $1 }'
}

EXPLICIT=$((${#PAGES[@]} > 0))
if ((! EXPLICIT)) && [[ -d "$ROOT/docs/upstream" ]]; then
  while IFS= read -r path; do
    PAGES+=("${path#"$ROOT"/}")
  done < <(find "$ROOT/docs/upstream" -type f -name '*.md' | sort)
fi

page_file() {
  if [[ "$1" == /* || -f "$1" ]]; then printf '%s' "$1"; else printf '%s' "$ROOT/$1"; fi
}

OWN="${GITHUB_REPOSITORY:-}"
own_pinned() {
  [[ "$MODE" != links ]] && grep -qE 'https://github\.com/[^/]+/[^/]+/blob/[0-9a-f]{40}/[^#[:space:]]+#L[0-9]' "$1" || return 1
  if [[ -z "$OWN" ]] && url="$(git -C "$ROOT" remote get-url origin 2>/dev/null)" &&
    [[ "$url" =~ github\.com[:/]([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)$ ]]; then
    OWN="${BASH_REMATCH[1]%.git}"
  fi
  [[ -n "$OWN" ]] && grep -qiF "https://github.com/$OWN/blob/" "$1"
}

GIT_PAGES=()
OWN_PAGES=()
for page in ${PAGES[@]+"${PAGES[@]}"}; do
  file="$(page_file "$page")"
  [[ -f "$file" ]] || die "$page: no such file"
  own=0
  own_pinned "$file" && own=1 && OWN_PAGES+=("$page")
  parse_marker "$file"
  case $? in
    0) GIT_PAGES+=("$page") ;;
    2) die "$page: marker line names a pin but does not match the git form (see docs/contracts/upstream-drift/README.md, \"Pinned git upstreams\")" ;;
    *) ((EXPLICIT && ! own)) && die "$page: no git pin marker" ;;
  esac
done
declare -A COUNTED=() DRIFTED=()
for page in ${GIT_PAGES[@]+"${GIT_PAGES[@]}"} ${OWN_PAGES[@]+"${OWN_PAGES[@]}"}; do COUNTED[$page]=1; done
pages=${#COUNTED[@]}

FINDINGS=()
REPORT=()
UNREACHABLE=()

unreachable_page() {
  UNREACHABLE+=("$page: $o/$r refused the token (IP allow list) and an anonymous git read failed ($PAGE_UNREACH); not checked")
  REPORT+=("page repo=$o/$r pin=${pin:0:12} head=unknown status=unreachable path=$page")
}
links_checked=0

for page in ${GIT_PAGES[@]+"${GIT_PAGES[@]}"}; do
  file="$(page_file "$page")"
  parse_marker "$file"
  parse_links "$file"
  o="$P_OWNER" r="$P_REPO" pin="$P_PIN" scope="$P_SCOPE"
  repo_key="$o/$r"
  PAGE_UNREACH=""
  if [[ -z "$FIXTURE" ]]; then
    OUT_API="" API_STATUS="" rc=5
    [[ -n "${REST[$repo_key]:-}" ]] || {
      anon_fetch "$o" "$r" "$pin"
      rc=$?
    }
    if ((rc == 0)); then
      GIT[$repo_key]=1
    elif ((rc == 5)); then
      REST[$repo_key]=1 PAGE_UNREACH="" rc=6
      [[ -n "${ANON[$o]:-}" ]] || {
        api "$o" "repos/$o/$r/git/commits/$pin"
        rc=$?
      }
    fi
    if ((rc == 6)); then
      OUT_API="" API_STATUS=""
      anon_fetch "$o" "$r" "$pin"
      rc=$?
    fi
    case $rc in
      0) ;;
      5)
        unreachable_page
        continue
        ;;
      *) die "$page: pin $o/$r@$pin is not a commit upstream (or gh api failed): $(jq -r '.message // empty' <<<"$OUT_API" 2>/dev/null)${API_STATUS:+ (HTTP $API_STATUS)}" ;;
    esac
  fi

  if [[ -n "$scope" ]]; then
    tree_list "$o" "$r" "$pin" "$scope"
    if [[ -n "$PAGE_UNREACH" ]]; then
      unreachable_page
      continue
    fi
    [[ -n "$OUT_TREE" ]] || die "$page: scope $scope/ does not exist in $o/$r@$pin"
  fi

  if [[ "$MODE" == links ]]; then
    found=${#FINDINGS[@]}
    for i in "${!L_LINE[@]}"; do
      links_checked=$((links_checked + 1))
      status="${L_FORM[i]}"
      if [[ "$status" == ok && "${L_REF[i]}" != "$pin" ]]; then
        status=wrong-sha
      elif [[ "$status" == ok ]]; then
        tree_list "$o" "$r" "$pin" "${L_PATH[i]}"
        [[ -n "$OUT_TREE" ]] || status=missing-at-pin
      fi
      [[ "$status" == ok ]] || FINDINGS+=("$page:${L_LINE[i]}: $status ${L_URL[i]}")
    done
    if [[ -n "$PAGE_UNREACH" ]]; then
      FINDINGS=("${FINDINGS[@]:0:found}")
      unreachable_page
    fi
    continue
  fi

  head_sha "$o" "$r"
  head="$OUT_SHA"
  if [[ -n "$PAGE_UNREACH" ]]; then
    unreachable_page
    continue
  fi
  page_events=()
  page_report=()
  covered=()

  for i in "${!L_LINE[@]}"; do
    [[ "${L_FORM[i]}" == ok ]] || continue
    covered+=("${L_PATH[i]}")
  done

  if [[ -z "$scope" ]] && ((${#covered[@]} == 0)); then
    REPORT+=("page repo=$o/$r pin=${pin:0:12} head=${head:0:12} status=untracked path=$page")
    continue
  fi

  for i in "${!L_LINE[@]}"; do
    [[ "${L_FORM[i]}" == ok ]] || continue
    p="${L_PATH[i]}" n="${L_LINE[i]}"
    tree_list "$o" "$r" "$pin" "$p"
    at_pin="$OUT_TREE"
    tree_list "$o" "$r" "$head" "$p"
    at_head="$OUT_TREE"
    if ((L_MAP[i])); then
      if [[ -n "$at_pin" && -z "$at_head" ]]; then
        page_events+=("$page:$n: $o/$r removed unit $p")
        page_report+=("removed-unit path=$p")
      fi
      continue
    fi
    changes="$(diff_trees "$at_pin" "$at_head")"
    if [[ -z "$changes" ]]; then
      page_report+=("row line=$n status=unchanged path=$p")
      continue
    fi
    while IFS= read -r change; do
      page_events+=("$page:$n: $o/$r ${change%% *} ${change#* }")
      page_report+=("row line=$n status=${change%% *} path=${change#* }")
    done <<<"$changes"
  done

  if [[ -n "$scope" ]]; then
    tree_list "$o" "$r" "$pin" "$scope"
    at_pin="$OUT_TREE"
    tree_list "$o" "$r" "$head" "$scope"
    at_head="$OUT_TREE"
    while IFS= read -r change; do
      [[ "$change" == "A "* ]] || continue
      added="${change#A }"
      hit=0
      for c in ${covered[@]+"${covered[@]}"}; do
        if [[ "$added" == "$c" || "$added" == "$c"/* ]]; then
          hit=1
          break
        fi
      done
      ((hit)) && continue
      page_events+=("$page: $o/$r new unit $added")
      page_report+=("new-unit path=$added")
    done < <(diff_trees "$at_pin" "$at_head")
  fi

  if [[ -n "$PAGE_UNREACH" ]]; then
    unreachable_page
    continue
  fi
  status=clean
  if ((${#page_events[@]} > 0)); then
    status=drift
    DRIFTED[$page]=1
    FINDINGS+=("${page_events[@]}")
  fi
  REPORT+=("page repo=$o/$r pin=${pin:0:12} head=${head:0:12} status=$status path=$page")
  for kind in row new-unit removed-unit; do
    for line in ${page_report[@]+"${page_report[@]}"}; do
      [[ "$line" == "$kind "* ]] && REPORT+=("$line")
    done
  done
done

if ((${#OWN_PAGES[@]} > 0)); then
  own_report="$(bash "$SCRIPT_DIR/upstream-drift-own-pins.sh" "$OWN" "${OWN_PAGES[@]}")" || exit 2
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    REPORT+=("$line")
    if [[ "$line" =~ ^page\ .*\ status=([a-z]+)\ path=(.+)$ ]]; then
      page="${BASH_REMATCH[2]}"
      [[ "${BASH_REMATCH[1]}" == drift ]] && DRIFTED[$page]=1
    elif [[ "$line" =~ ^row\ line=([0-9]+)\ status=([MD])\ path=(.+)$ ]]; then
      FINDINGS+=("$page:${BASH_REMATCH[1]}: $OWN ${BASH_REMATCH[2]} ${BASH_REMATCH[3]}")
    fi
  done <<<"$own_report"
fi
drifted=${#DRIFTED[@]}

if ((${#UNREACHABLE[@]} > 0)); then
  printf '%s: %s\n' "$SELF" "${UNREACHABLE[@]}" >&2
  [[ "$MODE" == report ]] || exit 2
fi

if [[ "$MODE" == links ]]; then
  if ((${#FINDINGS[@]} > 0)); then
    printf '%s\n' "${FINDINGS[@]}" >&2
    printf '%s: %d of %d link(s) are not ok at the page pin.\n' "$SELF" "${#FINDINGS[@]}" "$links_checked" >&2
    exit 1
  fi
  printf 'upstream records: %d links ok across %d pages\n' "$links_checked" "${#GIT_PAGES[@]}"
  exit 0
fi

if [[ "$MODE" == report ]]; then
  ((${#REPORT[@]} > 0)) && printf '%s\n' "${REPORT[@]}"
fi

if ((drifted > 0)); then
  printf '%s\n' "${FINDINGS[@]}" >&2
  printf '%s: %d of %d page(s) show upstream drift; re-audit the rows named above (docs/contracts/upstream-drift/README.md, "Pinned git upstreams").\n' \
    "$SELF" "$drifted" "$pages" >&2
  exit 1
fi

[[ "$MODE" == report ]] || printf 'upstream records: %d pages, no drift\n' "$pages"
exit 0
