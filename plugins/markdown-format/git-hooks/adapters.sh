#!/bin/sh
# shellcheck shell=bash
# shellcheck disable=SC2154 # false-positive: the MD_* gate results come from markdown-gates.sh, sourced first

# shellcheck disable=SC2034 # false-positive: read by resolve-tool.sh
RT_PLUGIN=markdown-format
RT_IDS=markdown
RT_DRIFT_CONFIGS=".markdownlint-cli2.jsonc .markdownlint-cli2.yaml .markdownlint-cli2.cjs .markdownlint-cli2.mjs .markdownlint.jsonc .markdownlint.json .markdownlint.yaml .markdownlint.yml .markdownlint.cjs .markdownlint.mjs"
MF_INSTALL='npm i -D markdownlint-cli2, or another method at https://github.com/DavidAnson/markdownlint-cli2'
MF_HELD=()
MF_STD=""
export MF_STD

mf__std() {
  [[ "${MF_STD_FOR:-}" == "$1" ]] && return 0
  MF_STD_FOR="$1" MF_STD=""
  rt_standards_file "$1" .markdownlint-cli2.jsonc || return 0
  local MD_CODE_CONFIGS=() MD_TRUST_BLOCK=""
  if md_classify "$RT_STANDARDS_FILE"; then
    if [[ -n "$MD_TRUST_BLOCK" ]]; then
      mf__std_unused "it holds a backslash after a double quote on one line, so nobody can tell whether it runs code" "remove that backslash"
    else
      mf__std_unused "it names customRules, markdownItPlugins or outputFormatters, which run code" "remove them from it"
    fi
  elif [[ "$RT_STANDARDS_FILE" != "$RT__STD_DIR/.markdownlint-cli2.jsonc" ]] &&
    mf__extends_by_relative_name "$RT_STANDARDS_FILE"; then
    mf__std_unused "it extends another file or package, and hooks read this one file only" "replace extends by the settings it brings in"
  else
    MF_STD="$RT_STANDARDS_FILE"
  fi
  return 0
}

mf__extends_by_relative_name() {
  awk '
    { text = text $0 "\n" }
    END {
      while (match(text, /"[^"]*"|\/\/[^\n]*|\/[*]([^*]|[*]+[^*\/])*[*]+\/|[^ \t\r\n]/)) {
        token = substr(text, RSTART, RLENGTH); text = substr(text, RSTART + RLENGTH)
        if (token !~ /^\/[\/*]/) code = code token
      }
      exit code !~ /"extends":"[^\/]/
    }' "$1" 2>/dev/null
}

mf__std_unused() {
  local update
  update="in $(printf '%q' "$RT__STD_DIR") run $ORG_FETCH"
  [[ "$RT_STANDARDS_FILE" != "$RT__STD_DIR/.markdownlint-cli2.jsonc" ]] ||
    update="replace $(printf '%q' "$RT_STANDARDS_FILE") by the merged file"
  printf 'markdown-format: .markdownlint-cli2.jsonc of %s was not used, so this check lacks the organization configuration: %s. Fix: %s in %s, merge that, then %s. Not a fix: a copy of the file here, or an approval.\n' \
    "$ORG_REPOSITORY" "$1" "$2" "$ORG_REPOSITORY" "$update" >&2
}

mf__reason() {
  case "$1" in
    gate) MF_REASON="can run repository code and is not approved" ;;
    unverifiable) MF_REASON="cannot be verified free of repository code" ;;
    unpinnable) MF_REASON="names code through an expression no approval can pin" ;;
    *) MF_REASON="can run repository code and there is no approval store" ;;
  esac
}

mf_trust_notices() {
  local held configs verdict dir msg
  for held in ${MF_HELD[@]+"${MF_HELD[@]}"}; do
    IFS=$'\t' read -r configs verdict dir <<<"$held"
    mf__reason "$verdict"
    msg="markdown-format trust gate: markdownlint-cli2 skipped for files under $configs; it $MF_REASON"
    if [[ "$verdict" != gate ]]; then
      msg="$msg, so lint stays off."
    else
      msg="$msg. Approval is the user's."
      if ! checks_is_agent; then
        msg="$msg Review that config and every module it references, then run: mkdir -p '$dir' (any change to them revokes the approval)."
      fi
    fi
    printf '%s\n' "$msg" >&2
  done
}

mf_findings() {
  local status
  sed -n -E -e ':a' -e 's#^([^:]*)\\#\1/#' -e 'ta' -e 's#^\./##' \
    -e 's/^([^:]+):([0-9]+)(:[0-9]+)? ((error|warning) )?(MD[0-9]+\/.*)$/\1:\2: \6/p'
  status=$?
  ((status == 0)) || checks_tool_failed sed "$status" 'reading the markdownlint findings'
  return "$status"
}

rt_wants() {
  case "$1" in
    .githooks/*) return 1 ;;
    *.md | *.mdc) return 0 ;;
    *) return 1 ;;
  esac
}

mf__bin() {
  if [[ -z "${MF_ON_PATH:-}" ]]; then
    MF_ON_PATH=no
    command -v markdownlint-cli2 >/dev/null 2>&1 && MF_ON_PATH=yes
  fi
  RT_BIN=markdownlint-cli2
  [[ "$MF_ON_PATH" == yes ]] && return 0
  if [[ "${MF_BIN_FOR:-}" != "$1|$2" ]]; then
    local bin
    MF_BIN_FOR="$1|$2" MF_BIN=markdownlint-cli2
    if bin="$(md_local_bin "$1" "$2")"; then
      [[ "$bin" == /* || "$bin" == [A-Za-z]:[\\/]* ]] || bin="$2/${bin#./}"
      MF_BIN="$bin"
    fi
  fi
  RT_BIN="$MF_BIN"
}

mf__rel() {
  MF_REL="${1#./}"
  MF_REL="${MF_REL#"$2"/}"
}

mf__detail() {
  local bin
  if [[ -n "$1" ]]; then
    mf__rel "$1" "$2"
  else
    MF_REL="the standards .markdownlint-cli2.jsonc"
  fi
  bin="${RT_BIN#"$2"/}"
  bin="${bin#"$3"/}"
  [[ "$bin" == markdownlint-cli2 ]] && bin="markdownlint-cli2 on PATH"
  RT_DETAIL="config $MF_REL; binary $bin"
  [[ -z "$1" || -z "$MF_STD" ]] || RT_DETAIL="${RT_DETAIL/; binary/ over the standards config; binary}"
}

mf__hold() {
  local c configs="" entry
  for c in "${MD_CODE_CONFIGS[@]}"; do
    mf__rel "$c" "$1"
    configs+="${configs:+, }$MF_REL"
  done
  mf__reason "$MD_TRUST"
  RT_DETAIL="config $configs $MF_REASON"
  entry="$configs"$'\t'"$MD_TRUST"$'\t'"$MD_TRUST_DIR"
  for c in ${MF_HELD[@]+"${MF_HELD[@]}"}; do
    [[ "$c" == "$entry" ]] && return 0
  done
  MF_HELD+=("$entry")
}

rt_adapter() {
  local f="$2" root="$3" dir name croot
  if [[ "$f" != /* && "$f" != [A-Za-z]:[\\/]* && "$root" == "$PWD" ]]; then
    croot=.
    md_config_state "$f" .
    dir="${f%/*}"
    [[ "$dir" == "$f" ]] && dir=.
  else
    [[ "$f" == /* || "$f" == [A-Za-z]:[\\/]* ]] || f="$root/$f"
    name="${f##*/}"
    dir="$(cd -P -- "${f%/*}" 2>/dev/null && pwd -P)" || return 1
    if [[ "${MF_PROOT_FOR:-}" != "$root" ]]; then
      MF_PROOT="$(cd -P -- "$root" 2>/dev/null && pwd -P)" || return 1
      MF_PROOT_FOR="$root"
    fi
    croot="$MF_PROOT"
    md_config_state "$dir/$name" "$croot"
  fi
  mf__std "$root"
  case "$MD_STATE" in
    none)
      if [[ -z "$MF_STD" ]]; then
        RT_DETAIL="no markdownlint config"
        return 1
      fi
      ;;
    code)
      md_trust "$croot"
      if [[ "$MD_TRUST" != approved ]]; then
        mf__hold "$croot"
        return 1
      fi
      ;;
    *) ;;
  esac
  mf__bin "$dir" "$root"
  mf__detail "$MD_NEAREST" "$croot" "$root"
  RT_ADAPTER=markdownlint-cli2 RT_TOOL=markdownlint-cli2 RT_DIR="$root" RT_INSTALL="$MF_INSTALL"
  RT_CONFIGS="$RT_DRIFT_CONFIGS"
  # shellcheck disable=SC2016  # false-positive: the command text sh -c expands, with RT_BIN and the files
  case "$1" in
    format) RT_SCRIPT='for f do set -- "$@" ":$f"; shift; done; exec "$RT_BIN" --no-globs ${MF_STD:+--config "$MF_STD"} --fix "$@"' ;;
    *) RT_SCRIPT='for f do set -- "$@" ":$f"; shift; done; exec "$RT_BIN" --no-globs ${MF_STD:+--config "$MF_STD"} "$@"' ;;
  esac
}

rt_adapter_in_repo() {
  local c found=""
  for c in $RT_DRIFT_CONFIGS; do
    [[ -f "$2/$c" ]] && found="$c" && break
  done
  if [[ -z "$found" ]]; then
    local specs=()
    for c in $RT_DRIFT_CONFIGS; do
      specs+=(":(glob)**/$c")
    done
    found="$(rt_git -C "$2" ls-files -- "${specs[@]}" 2>/dev/null | grep -v -e '^node_modules/' -e '/node_modules/' | head -n 1)"
  fi
  mf__std "$2"
  if [[ -z "$found" && -z "$MF_STD" ]]; then
    RT_DETAIL="no markdownlint config"
    return 1
  fi
  mf__bin "$2" "$2"
  RT_ADAPTER=markdownlint-cli2 RT_TOOL=markdownlint-cli2
  mf__detail "$found" "$2" "$2"
}

MF_US=$'\x1f' MF_RS=$'\x1e'
mf_yes="$MF_US" mf_no="$MF_US"
mf_bases=() mf_spines=() mf_checks=() mf_mirrors=() mf_made=() mf_copies=()

mf_nm_ok() {
  local nm=node_modules
  [[ "$1" == . ]] || nm="$1/node_modules"
  [[ "$mf_yes" == *"$MF_US$1$MF_US"* ]] && return 0
  [[ "$mf_no" == *"$MF_US$1$MF_US"* ]] && return 1
  if [[ -d "$nm" && ! -L "$nm" && -z "$(git ls-files -- ":(literal)$nm" 2>/dev/null)" ]] &&
    git check-ignore -q "$nm/.cache" 2>/dev/null; then
    mf_yes+="$1$MF_US"
    return 0
  fi
  mf_no+="$1$MF_US"
  return 1
}

mf_base() {
  local d="${1%/*}"
  [[ "$d" == "$1" ]] && d=.
  [[ "${MF_BASE_FOR:-}" == "$d" ]] && return 0
  MF_BASE_FOR="$d"
  md_config_state "$1" .
  d="${MD_NEAREST%/*}"
  [[ "$d" == "$MD_NEAREST" ]] && d=.
  d="${d#./}"
  while :; do
    MF_BASE="$d"
    mf_nm_ok "$d" && return 0
    [[ "$d" == . ]] && break
    if [[ "$d" == */* ]]; then d="${d%/*}"; else d=.; fi
  done
  MF_BASE=""
}

mf_mirror_add() {
  local d="$2" k cache m
  mf_base "$2"
  for ((k = 0; k < ${#mf_bases[@]}; k++)); do
    [[ "${mf_bases[k]}" == "$MF_BASE" ]] && break
  done
  if ((k == ${#mf_bases[@]})); then
    mf_bases[k]="$MF_BASE" mf_spines[k]="$MF_US.$MF_US" mf_checks[k]="$MF_US"
    mf_mirrors[k]="$CHECKS_TMP/mirror$k"
    if [[ -n "$MF_BASE" ]] && cache="$MF_BASE/node_modules/.cache/markdown-format" && cache="${cache#./}" &&
      mf_mkdir "$cache" 2>/dev/null && m="$(mktemp -d "$PWD/$cache/$3.XXXXXX" 2>/dev/null)"; then
      mf_made+=("$m")
      mf_mirrors[k]="$m"
    fi
  fi
  mf_checks[k]+="$2$MF_US"
  mf_copies[$1]="${mf_copies[$1]:-}$k$MF_RS$2$MF_US"
  while [[ "$d" == */* ]]; do
    d="${d%/*}"
    [[ "${mf_spines[k]}" == *"$MF_US$d$MF_US"* ]] || mf_spines[k]+="$d$MF_US"
  done
  MF_K=$k
}

mf_link() {
  local r="${1#./}"
  [[ -e "$mirror/$r" || -L "$mirror/$r" || "$checked" == *"$MF_US$r$MF_US"* ]] && return 0
  case "$r" in *.md | *.mdc | *.markdown) return 0 ;; *) ;; esac
  [[ "$r" == */* && ! -d "$mirror/${r%/*}" ]] && mf_mkdir "$mirror/${r%/*}"
  mf_symlink "$PWD/$r" "$mirror/$r"
}

mf_mirror_fill() {
  local proot k mirror checked configs rest d name m f
  proot="$(pwd -P)"
  for ((k = 0; k < ${#mf_bases[@]}; k++)); do
    mirror="${mf_mirrors[k]}" checked="${mf_checks[k]}"
    configs=()
    rest="${mf_spines[k]#"$MF_US"}"
    while [[ -n "$rest" ]]; do
      d="${rest%%"$MF_US"*}"
      rest="${rest#*"$MF_US"}"
      mf_mkdir "$mirror/$d"
      mf_nm_ok "$d" && mf_link "$d/node_modules"
      for name in $RT_DRIFT_CONFIGS .gitignore; do
        [[ -f "$d/$name" ]] || continue
        mf_link "$d/$name"
        [[ "$name" == .gitignore ]] || configs+=("$d/$name")
      done
    done
    if ((${#configs[@]})); then
      MD_MODULES=() MD_TRUST_BLOCK=""
      MD_LINK_ONLY=1 md_collect_modules "$proot" "${configs[@]}" || :
      for m in ${MD_MODULES[@]+"${MD_MODULES[@]}"}; do
        mf_link "${m#"$proot"/}"
      done
    fi
    rest="${checked#"$MF_US"}"
    while [[ -n "$rest" ]]; do
      f="${rest%%"$MF_US"*}"
      rest="${rest#*"$MF_US"}"
      mf_copy "$f" "$mirror/$f"
    done
  done
}

mf_mirror_run() {
  local out="$CHECKS_TMP/markdownlint" rc=0 one i k e rest copies
  : >"$out"
  for ((k = 0; k < ${#mf_bases[@]}; k++)); do
    for ((i = 0; i < RT_GN; i++)); do
      copies=()
      rest="${mf_copies[i]:-}"
      while [[ -n "$rest" ]]; do
        e="${rest%%"$MF_US"*}"
        rest="${rest#*"$MF_US"}"
        [[ "${e%%"$MF_RS"*}" == "$k" ]] && copies+=("${mf_mirrors[k]}/${e#*"$MF_RS"}")
      done
      ((${#copies[@]})) || continue
      rt_use "$i"
      RT_DIR="${mf_mirrors[k]}"
      rt_run "${copies[@]}" >>"$out" 2>&1
      one=$?
      ((one > rc)) && rc=$one
    done
  done
  if ((rc > 1)); then
    printf 'markdown-format: markdownlint-cli2 failed:\n' >&2
    cat "$out" >&2
    return 1
  fi
  mf_findings <"$out" >"$1" || return 1
  if ((rc != 0)) && [[ ! -s "$1" ]]; then
    printf 'markdown-format: markdownlint-cli2 exited %s and reported no <path>:<line> finding, so the change was not checked:\n' "$rc" >&2
    cat "$out" >&2
    return 1
  fi
}
