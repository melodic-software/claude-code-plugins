# GENERATED from lib/org-standards-checkout.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# shellcheck shell=bash
# shellcheck disable=SC2310  # every function here answers through its return code; callers branch on it
# The checkout cache of org-standards.sh, sourced by it; die, note, as_is, git and net_git come from it.

CACHE="${ORG_STANDARDS_CACHE:-${XDG_CACHE_HOME:-${HOME:+$HOME/.cache}}}"
[[ -z "$CACHE" ]] || [[ -n "${ORG_STANDARDS_CACHE:-}" ]] || CACHE="$CACHE/claude-code-plugins/org-standards"
[[ -z "$CACHE" ]] || [[ "$CACHE" == /* ]] || CACHE="$PWD/$CACHE"
need_cache() {
  [[ -n "$CACHE" ]] || die "no cache directory: set HOME, XDG_CACHE_HOME or ORG_STANDARDS_CACHE"
  as_is "$CACHE" || die "the cache directory $CACHE holds a control character or invalid UTF-8"
}
STATE="$CACHE/.state"
SHA_RE='^[0-9a-f]{40}([0-9a-f]{24})?$'
cache_git() { mkdir -p "$CACHE" && GIT_CEILING_DIRECTORIES="${CACHE%/*}" git -C "$CACHE" "$@"; }
clear_links() {
  local p=$1 chain=() link
  while [[ "$p" == "$CACHE"/* ]]; do
    chain=("$p" ${chain[@]+"${chain[@]}"})
    p=${p%/*}
  done
  for link in ${chain[@]+"${chain[@]}"}; do
    [[ -L "$link" ]] || continue
    note "$link is a symbolic link; removed, so the entry is built inside the cache"
    rm -f -- "$link" || return 1
  done
}
place() {
  local tmp=$1 dest=$2 leaf
  mv -T "$tmp" "$dest" 2>/dev/null && return 0
  leaf=$(basename "$tmp")
  if [[ ! -e "$dest" ]] && mv "$tmp" "$dest" 2>/dev/null && [[ -e "$dest/$leaf" ]]; then
    rm -rf "${dest:?}/$leaf"
  fi
  [[ ! -e "$tmp" ]] || rm -rf "${tmp:?}"
}

layer_checkout() {
  local repo=$1 sha=$2 verify=$3 dest tmp peeled="$STATE/$1@$2.commit" commit=""
  [[ -f "$peeled" ]] && read -r commit <"$peeled" || true
  [[ "$commit" =~ $SHA_RE ]] && sha=$commit
  dest="$CACHE/$repo@$sha"
  clear_links "$dest" || return 4
  [[ -d "$dest/.git" ]] && {
    printf '%s\n' "$dest"
    return 0
  }
  mkdir -p "$(dirname "$dest")"
  tmp=$(mktemp -d "$(dirname "$dest")/.build.XXXXXX")
  if ! { cache_git init -q "$tmp" && git -C "$tmp" remote add origin "${ORG_STANDARDS_GIT_BASE:-https://github.com}/$repo.git"; }; then
    rm -rf "${tmp:?}"
    return 4
  fi
  if [[ "$verify" -eq 1 ]]; then
    if ! net_git -C "$tmp" fetch --quiet --filter=blob:none --no-tags origin \
      '+refs/heads/*:refs/remotes/origin/*' '+refs/tags/*:refs/tags/*'; then
      rm -rf "${tmp:?}"
      return 4
    fi
    if ! commit=$(GIT_NO_LAZY_FETCH=1 git -C "$tmp" rev-parse --verify --quiet "$sha^{commit}" 2>/dev/null) ||
      [[ -z "$(GIT_NO_LAZY_FETCH=1 git -C "$tmp" for-each-ref --count=1 --contains "$commit" 2>/dev/null)" ]]; then
      rm -rf "${tmp:?}"
      return 6
    fi
    if [[ "$commit" != "$sha" ]]; then
      printf '%s\n' "$commit" | write_atomic "$peeled"
      sha=$commit
      dest="$CACHE/$repo@$sha"
      clear_links "$dest" || {
        rm -rf "${tmp:?}"
        return 4
      }
      [[ ! -d "$dest/.git" ]] || {
        rm -rf "${tmp:?}"
        printf '%s\n' "$dest"
        return 0
      }
    fi
  elif ! net_git -C "$tmp" fetch --quiet --depth=1 origin "$sha"; then
    rm -rf "${tmp:?}"
    return 4
  fi
  if ! checkout_git "$tmp" -c core.symlinks=false -c advice.detachedHead=false checkout --quiet --detach "$sha" >/dev/null 2>&1; then
    rm -rf "${tmp:?}"
    return 4
  fi
  place "$tmp" "$dest"
  [[ -d "$dest/.git" ]] && printf '%s\n' "$dest"
}

no_link_below_cache() {
  local p=$1
  while [[ "$p" != "$CACHE" && "$p" != / && "$p" != . ]]; do
    [[ ! -L "$p" ]] || {
      note "$p is a symbolic link; not written"
      return 1
    }
    p=$(dirname "$p")
  done
}

write_atomic() {
  local dir tmpf
  dir=$(dirname "$1")
  [[ "$1" == "$STATE"/* ]] || {
    note "$1 is outside the reader's state; not written"
    return 1
  }
  no_link_below_cache "$1" || return 1
  mkdir -p "$dir" 2>/dev/null || true
  no_link_below_cache "$1" || return 1
  tmpf=$(mktemp "$dir/.tmp.XXXXXX") || return 1
  cat >"$tmpf" && mv -f "$tmpf" "$1" && return 0
  rm -f "$tmpf"
  return 1
}

live_sha() {
  local repo=$1 stamp sha now at=0
  stamp="$STATE/$repo@main"
  now=$(date +%s)
  if [[ -f "$stamp" ]]; then read -r sha at <"$stamp" || true; fi
  [[ "${sha:-}" =~ $SHA_RE && "$at" =~ ^[0-9]+$ ]] || {
    sha=""
    at=0
  }
  if [[ -n "${sha:-}" ]] && [[ $((now - at)) -lt "${ORG_STANDARDS_TTL:-3600}" ]] && [[ -d "$CACHE/$repo@$sha/.git" ]]; then
    printf '%s\n' "$sha"
    return 0
  fi
  local fresh
  mkdir -p "$CACHE"
  fresh=$(net_git -C "$CACHE" ls-remote "${ORG_STANDARDS_GIT_BASE:-https://github.com}/$repo.git" refs/heads/main | awk 'NR == 1 { print $1 }') || fresh=""
  [[ "$fresh" =~ $SHA_RE ]] || fresh=""
  if [[ -z "$fresh" ]]; then
    [[ -n "${sha:-}" ]] && [[ -d "$CACHE/$repo@$sha/.git" ]] || return 4
    note "refreshing $repo failed; using its main as cached at ${sha:0:12}"
    printf '%s\n' "$sha"
    return 0
  fi
  printf '%s %s\n' "$fresh" "$now" | write_atomic "$stamp"
  printf '%s\n' "$fresh"
}

prune_checkouts() {
  local repo=$1 active=$2 d newest="" old entries=()
  touch -- "$active" 2>/dev/null || true
  for d in "$CACHE/$repo"@*; do
    [[ "$d" != "$active" && -d "$d" && ! -L "$d" && "${d##*@}" =~ $SHA_RE ]] || continue
    entries+=("$d")
    [[ -n "$newest" && ! "$d" -nt "$newest" ]] || newest=$d
  done
  for d in ${entries[@]+"${entries[@]}"}; do
    [[ "$d" != "$newest" && -z "$(find "$d" -maxdepth 0 -mmin -1440 2>/dev/null)" ]] || continue
    old=$(mktemp -d "${d%/*}/.old.XXXXXX") || continue
    mv -- "$d" "$old/" 2>/dev/null || note "cannot prune $d"
    rm -rf "${old:?}" 2>/dev/null || note "cannot remove $old"
  done
}
