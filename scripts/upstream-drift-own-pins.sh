#!/usr/bin/env bash
set -uo pipefail
export LC_ALL=C

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
ROOT="$(cd "$SCRIPT_DIR/.." && pwd)" || exit 2
SELF="upstream-drift-own-pins"

die() {
  printf '%s: %s\n' "$SELF" "$*" >&2
  exit 2
}

case "${1:-}" in
  --help | -h)
    printf 'usage: %s <owner>/<repo> <page>...\n' "${0##*/}"
    exit 0
    ;;
  *) ;;
esac
(($# >= 2)) || die "usage: ${0##*/} <owner>/<repo> <page>..."
OWN="$1"
shift

command -v git >/dev/null 2>&1 || die "git is required"
HEAD="$(git -C "$ROOT" rev-parse -q --verify 'HEAD^{commit}')" || die "$ROOT: no HEAD commit"
TMP="$(mktemp -d)" || die "cannot create a temporary directory"
trap 'rm -rf "$TMP"' EXIT

PIN_RE="https://github\\.com/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+/blob/([0-9a-f]{40}|[0-9a-f]{64})/[^]#?()<>[:space:]\`\"'|[]+(\\?plain=1)?#L[0-9]+(-L[0-9]+)?"
LINK_RE='^https://github\.com/([^/]+/[^/]+)/blob/([0-9a-f]+)/([^?#]+)(\?plain=1)?#L([0-9]+)(-L([0-9]+))?$'

url_decode() {
  local s="${1//+/ }"
  printf '%b' "${s//%/\\x}"
}

declare -A HAVE=()
ensure_commit() {
  [[ -z "${HAVE[$1]:-}" ]] || return 0
  if ! git -C "$ROOT" cat-file -e "$1^{commit}" 2>/dev/null; then
    local depth=()
    [[ "$(git -C "$ROOT" rev-parse --is-shallow-repository)" == true ]] && depth=(--depth=1)
    git -C "$ROOT" fetch -q --no-tags "${depth[@]}" origin "$1" 2>"$TMP/err" ||
      die "$2: cannot fetch pinned commit $1 from origin: $(grep -v '^[[:space:]]*$' "$TMP/err" | tail -n 1)"
    git -C "$ROOT" cat-file -e "$1^{commit}" 2>/dev/null || die "$2: origin has no commit $1"
  fi
  HAVE[$1]=1
}

compare() {
  awk -v a="$1" '
    function t(s) { sub(/^[[:space:]]+/, "", s); sub(/[[:space:]]+$/, "", s); return s }
    NR == FNR { b[++m] = t($0); next }
    { h[++n] = t($0) }
    END {
      for (i = 1; i + m - 1 <= n; i++) {
        for (j = 1; j <= m && h[i + j - 1] == b[j]; j++);
        if (j > m) { if (i == a) { print "unchanged"; exit } if (!at) at = i }
      }
      print at ? "moved" : "M"
    }' "$TMP/block" "$TMP/head"
}

for page in "$@"; do
  if [[ "$page" == /* || -f "$page" ]]; then file="$page"; else file="$ROOT/$page"; fi
  [[ -f "$file" ]] || die "$page: no such file"
  shas=() rows=()
  declare -A DRIFT=()
  while IFS= read -r hit; do
    n="${hit%%:*}" url="${hit#*:}"
    [[ "$url" =~ $LINK_RE && "${BASH_REMATCH[1],,}" == "${OWN,,}" ]] || continue
    sha="${BASH_REMATCH[2]}" path="$(url_decode "${BASH_REMATCH[3]}")" a="${BASH_REMATCH[5]}" b="${BASH_REMATCH[7]:-${BASH_REMATCH[5]}}"
    where="$page:$n"
    ((a >= 1 && b >= a)) || die "$where: bad line range in $url"
    ensure_commit "$sha" "$where"
    git -C "$ROOT" cat-file -e "$sha:$path" 2>/dev/null || die "$where: $path is not in $sha"
    git -C "$ROOT" cat-file -p "$sha:$path" | awk -v a="$a" -v b="$b" 'NR >= a && NR <= b' >"$TMP/block"
    (($(wc -l <"$TMP/block") == b - a + 1)) || die "$where: $path has no lines $a-$b at $sha"
    label="$path#L$a"
    ((b > a)) && label+="-L$b"
    if git -C "$ROOT" cat-file -e "HEAD:$path" 2>/dev/null; then
      git -C "$ROOT" cat-file -p "HEAD:$path" >"$TMP/head"
      status="$(compare "$a")"
    else
      status=D
    fi
    [[ " ${shas[*]-} " == *" $sha "* ]] || shas+=("$sha")
    [[ "$status" == M || "$status" == D ]] && DRIFT[$sha]=1
    rows+=("$sha row line=$n status=$status path=$label")
  done < <(grep -noE "$PIN_RE" "$file")
  for sha in ${shas[@]+"${shas[@]}"}; do
    printf 'page repo=%s pin=%s head=%s status=%s path=%s\n' "$OWN" "${sha:0:12}" "${HEAD:0:12}" \
      "$([[ -n "${DRIFT[$sha]:-}" ]] && echo drift || echo clean)" "$page"
    for row in "${rows[@]}"; do
      [[ "$row" == "$sha "* ]] && printf '%s\n' "${row#"$sha" }"
    done
  done
  unset DRIFT
done
exit 0
