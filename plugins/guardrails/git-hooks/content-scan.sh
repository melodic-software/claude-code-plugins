# shellcheck shell=bash disable=SC2154 # here, CHECKS_TMP and CHECKS_MODE come from the entry and check-lib.sh

scan_asset_to() {
  printf -v "$1" '%s' "$here/${2##*/}"
  [[ -f "${!1}" ]] || printf -v "$1" '%s' "$here/../$2"
}
scan_asset_to secret_lib lib/secret-detection/secret-patterns.sh
scan_asset_to hook_json hooks/hook-json.sh
scan_asset_to hook_stdin hooks/hook-stdin.sh
scan_asset_to hook_git hooks/hook-git.sh
scan_asset_to hook_path hooks/hook-path.sh
scan_asset_to path_lib lib/path-detection/hardcoded-path-patterns.sh
scan_asset_to gitleaks_cfg_base git-hooks/gitleaks-content.toml
scan_asset_to gitleaks_scan git-hooks/gitleaks-scan.sh
# shellcheck source=../hooks/hook-json.sh
. "$hook_json" || return 1
# shellcheck source=../hooks/hook-stdin.sh
. "$hook_stdin" || return 1
# shellcheck source=../hooks/hook-git.sh
. "$hook_git" || return 1
# shellcheck source=../hooks/hook-path.sh
. "$hook_path" || return 1
# shellcheck source=../lib/secret-detection/secret-patterns.sh
. "$secret_lib" || return 1
# shellcheck source=../lib/path-detection/hardcoded-path-patterns.sh
. "$path_lib" || return 1
# shellcheck source=gitleaks-scan.sh
. "$gitleaks_scan" || return 1

MAX_BYTES=1048576
BINARY_WINDOW=8000
scan_error=/dev/null
other_parents=()
scan_ids=()
scan_commit=""

scan_tool() {
  local tool=$1 rc
  shift
  command "$tool" "$@"
  rc=$?
  case "$tool:$rc" in
    *:0 | *:141 | grep:1) ;;
    *) printf 'guardrails: %s exited %s during the content scan\n' "$tool" "$rc" >>"$scan_error" ;;
  esac
  return "$rc"
}
awk() { scan_tool awk "$@"; }
grep() { scan_tool grep "$@"; }
sed() { scan_tool sed "$@"; }
sort() { scan_tool sort "$@"; }
cut() { scan_tool cut "$@"; }

EXEMPT_LIST=docs/conventions/guardrails-content-exempt.tsv
repo_exempt=()

path_exempt() {
  local e
  for e in ${repo_exempt[@]+"${repo_exempt[@]}"}; do
    case "$e" in
      */) [[ "$1" == "$e"* ]] && return 0 ;;
      *) [[ "$1" == "$e" ]] && return 0 ;;
    esac
  done
  builtin_exempt "$1"
}

builtin_exempt() {
  case "$1" in
    *.claude/hooks/* | *.lefthook/*) return 0 ;;
    *settings.local.json | *CLAUDE.local.md) return 0 ;;
    */.venv/* | .venv/* | */node_modules/* | node_modules/*) return 0 ;;
    *.env.example | *.env.sample | *.env.template) return 0 ;;
    *.claude/skills/*/context/* | *.claude/skills/*/completed/*) return 0 ;;
    */lib/secret-detection/* | */lib/path-detection/*) return 0 ;;
    .githooks/guardrails/secret-patterns.sh | .githooks/guardrails/hardcoded-path-patterns.sh | \
      .githooks/guardrails/machine-path-patterns.sh | .githooks/guardrails/gitleaks-content.toml) return 0 ;;
    *) return 1 ;;
  esac
}

secret_exempt() {
  case "$1" in
    *tests/fixtures/* | *tests/testdata/* | *Tests/fixtures/* | *Tests/testdata/*) return 0 ;;
    *) builtin_exempt "$1" ;;
  esac
}

content_scan_init() {
  scan_error="$CHECKS_TMP/scan-error"
  local row
  repo_exempt=()
  while IFS= read -r row || [[ -n "$row" ]]; do
    row="${row%$'\r'}"
    row="${row%%$'\t'*}"
    [[ -n "$row" && "$row" != '#'* ]] && repo_exempt+=("$row")
  done < <(git show "refs/remotes/origin/HEAD:$EXEMPT_LIST" 2>/dev/null)
  scan_root="$PWD"
  local home="${HOME:-${USERPROFILE:-}}"
  home="${home%/}"
  if [[ -n "$home" ]] && [[ "$PWD/" == "$home"/* || "$home/" == "$PWD"/* ]]; then
    scan_root=""
  fi
  gl_available=0
  if [[ "$CHECKS_MODE" != worktree ]] && command -v gitleaks >/dev/null 2>&1; then
    gl_write_config && gl_available=1
  fi
}

load_blobs() {
  b_packed=() b_spaced=() b_bin=()
  if ! hook::read_supports_nchars; then
    load_blobs_one_by_one
  elif [[ "$CHECKS_MODE" == worktree ]]; then
    load_worktree_blobs
  else
    load_staged_blobs
  fi
}

load_blobs_one_by_one() {
  local i
  for ((i = 0; i < ${#paths[@]}; i++)); do
    if [[ "$CHECKS_MODE" == worktree ]]; then
      load_blob_from "$i" cat -- "${paths[i]}"
    else
      load_blob_from "$i" git cat-file blob "${keeps[i]}"
    fi
  done
}

load_blob_from() {
  local LC_ALL=C i=$1 pos
  shift
  b_packed[i]=$("$@" 2>/dev/null | tr -d '\0' && printf x) && [[ "${b_packed[i]}" == *x ]] || scan_failed "${paths[i]}"
  b_packed[i]=${b_packed[i]%x}
  b_spaced[i]=${b_packed[i]} b_bin[i]=0
  ((${#b_packed[i]} == psizes[i])) && return 0
  b_spaced[i]=$("$@" 2>/dev/null | tr '\0' ' ' && printf x) && [[ "${b_spaced[i]}" == *x ]] || scan_failed "${paths[i]}"
  b_spaced[i]=${b_spaced[i]%x}
  read -r pos _ < <(cmp -l -- <("$@" 2>/dev/null) <("$@" 2>/dev/null | tr '\0' ' ') 2>/dev/null)
  [[ "$pos" =~ ^[0-9]+$ ]] || scan_failed "${paths[i]}"
  ((pos > BINARY_WINDOW)) || b_bin[i]=1
}

load_worktree_blobs() {
  local LC_ALL=C i hdr
  for ((i = 0; i < ${#paths[@]}; i++)); do
    IFS= read -r -N "$((MAX_BYTES + 1))" "b_packed[i]" <"${paths[i]}" || [[ -r "${paths[i]}" ]] || scan_failed "${paths[i]}"
    b_spaced[i]="${b_packed[i]}" b_bin[i]=0
    ((${#b_packed[i]} == psizes[i])) && continue
    IFS= read -r -N "$((MAX_BYTES + 1))" "b_spaced[i]" < <(tr '\0' ' ' <"${paths[i]}")
    IFS= read -r -d '' -n "$BINARY_WINDOW" hdr <"${paths[i]}" && ((${#hdr} < BINARY_WINDOW)) && b_bin[i]=1
  done
}

load_staged_blobs() {
  local raw="$CHECKS_TMP/blobs"
  local -a starts=()
  ((${#keeps[@]})) || return 0
  printf '%s\n' "${keeps[@]}" >"$raw.ids" || scan_failed "${paths[0]}"
  blob_stream | tr -cd '\0' >"$raw.nulbytes"
  ((PIPESTATUS[0] == 0 && PIPESTATUS[1] == 0)) || scan_failed "${paths[0]}"
  if [[ ! -s "$raw.nulbytes" ]]; then
    read_spaced_blobs 5< <(blob_stream)
    return 0
  fi
  read_spaced_blobs 5< <(blob_stream | tr '\0' ' ')
  read_packed_blobs
}

read_spaced_blobs() {
  local LC_ALL=C i hdr lf pos=1
  for ((i = 0; i < ${#keeps[@]}; i++)); do
    IFS= read -r hdr <&5 && [[ "$hdr" =~ ^[0-9]+$ ]] && IFS= read -r -N "$hdr" "b_spaced[i]" <&5 &&
      IFS= read -r -N 1 lf <&5 && [[ "$lf" == $'\n' && ${#b_spaced[i]} == "$hdr" ]] || scan_failed "${paths[i]}"
    pos=$((pos + ${#hdr} + 1))
    starts[i]="$pos $hdr"
    pos=$((pos + hdr + 1))
    b_packed[i]="${b_spaced[i]}" b_bin[i]=0
  done
}

read_packed_blobs() {
  local LC_ALL=C i hdr lf n pos
  local -a counts=() firsts=()
  cmp -l -- <(blob_stream) <(blob_stream | tr '\0' ' ') >"$raw.nuls" 2>/dev/null
  (($? < 2)) || scan_failed "${paths[0]}"
  printf '%s\n' "${starts[@]}" >"$raw.layout" || scan_failed "${paths[0]}"
  awk -v layout="$raw.layout" '
    BEGIN { while ((got = (getline l < layout)) > 0) { split(l, r, " "); m++; s[m] = r[1] + 0; e[m] = r[1] + r[2] - 1; first[m] = -1 } if (got < 0) exit 2; j = 1 }
    { o = $1 + 0; while (j <= m && o > e[j]) j++; if (j > m || o < s[j]) exit 3; c[j]++; if (first[j] < 0) first[j] = o - s[j] }
    END { for (k = 1; k <= m; k++) print c[k] + 0, first[k] }' "$raw.nuls" >"$raw.counts" || scan_failed "${paths[0]}"
  i=0
  while read -r n pos; do
    counts[i]=$n firsts[i]=$pos
    i=$((i + 1))
  done <"$raw.counts"
  ((i == ${#keeps[@]})) || scan_failed "${paths[0]}"
  for ((i = 0; i < ${#keeps[@]}; i++)); do
    IFS= read -r hdr <&5 && n=$((hdr - counts[i])) && IFS= read -r -N "$n" "b_packed[i]" <&5 &&
      IFS= read -r -N 1 lf <&5 && [[ "$lf" == $'\n' && ${#b_packed[i]} == "$n" ]] || scan_failed "${paths[i]}"
    ((firsts[i] < 0 || firsts[i] >= BINARY_WINDOW)) || b_bin[i]=1
  done 5< <(blob_stream | tr -d '\0')
}

blob_stream() {
  git cat-file --batch='%(objectsize)' <"$CHECKS_TMP/blobs.ids" 2>/dev/null
}

read_file() {
  local LC_ALL=C
  if hook::read_supports_nchars; then
    IFS= read -r -N "$((MAX_BYTES + 2))" "$1" <"$2"
  else
    IFS= read -r -d '' "$1" <"$2"
  fi
}

byte_count() {
  local LC_ALL=C
  blob_len=${#b_packed[$1]}
}

added_only() {
  LC_ALL=C awk -v ranges="$CHECKS_TMP/ranges" -v dir="$CHECKS_TMP/scan" '
    BEGIN { while ((got = (getline l < ranges)) > 0) { split(l, r, "\t"); k = ++n[r[1]]; s[r[1], k] = r[2] + 0; e[r[1], k] = r[3] + 0 } if (got < 0) exit 2 }
    left == "" {
      split($0, h, "\t"); want = h[2]; left = h[3] + 1; m = n[want] + 0; nr = 0
      if (dst != "") close(dst)
      dst = dir "/" h[1]; printf "" > dst; next
    }
    left == 1 { if ($0 != "") exit 3; left = ""; next }
    {
      left -= length($0) + 1
      if (left < 0) exit 3
      nr++; keep = 0
      for (i = 1; i <= m; i++) if (nr >= s[want, i] && nr <= e[want, i]) { keep = 1; break }
      print (keep ? $0 : "") > dst
      if (left == 0) left = ""
    }
    END { if (left != "") exit 3 }' "$1"
}

scan_failed() {
  printf 'guardrails: %s: could not be scanned (is %s full?); free space there, then %s again.\n' \
    "$1" "$CHECKS_TMP" "$(checks_git_verb)" >&2
  exit 1
}

tab=$'\t'
untag() {
  sort -s -t "$tab" -k1,1n -k2,2n "$1" | cut -f3-
}

secret_findings() {
  sed -n -e 's/^\(.*\) (line \([0-9,]*\))$/\2 \1/p' -e 's/^\(.* (line unknown)\)$/unknown \1/p' |
    while read -r nums label; do
      if [[ "$nums" == unknown ]]; then
        printf '%s\t0\t%s: secret or credential pattern: %s\n' "$2" "$1" "$label" >&3
        continue
      fi
      for n in ${nums//,/ }; do
        printf '%s\t0\t%s:%s: secret or credential pattern: %s\n' "$2" "$1" "$n" "$label"
      done
    done
}

hpp_judge() {
  hpp::scan_text "${texts[$1]}" "$scan_root" "$PWD/${names[$1]}" |
    HPP_FILE="${shown[$1]}" awk -v tag="${order[$1]}" '
      /^[^ \t].*:$/ && !/^[0-9]+:/ { label = substr($0, 1, length($0) - 1); next }
      match($0, /^[0-9]+:/) { printf "%s\t1\t%s:%s: machine-specific path (%s)\n", tag, ENVIRON["HPP_FILE"], substr($0, 1, RLENGTH - 1), label }' >>"${sinks[$1]}"
}

retyped_ranges() {
  local f p all="$CHECKS_TMP/retyped"
  : >"$all" || scan_failed .
  for f in "$@"; do
    [[ "$f" == *[\"\\[:cntrl:]]* ]] || printf '%s\t1\t2147483647\n' "$f" >>"$all" || scan_failed "$f"
  done
  for p in ${other_parents[@]+"${other_parents[@]}"}; do
    : >"$all.other"
    checks_added_ranges "$all.other" ACMRT "$p"
    checks_intersect_ranges "$all.other" "$all" >"$all.both" ||
      checks_tool_failed awk "$?" 'listing the lines the merge adds'
    mv "$all.both" "$all"
  done
  cat "$all" >>"$CHECKS_TMP/ranges" || scan_failed .
  cat "$all" >>"$CHECKS_TMP/path-ranges" || scan_failed .
}

oversize_notice() {
  printf 'guardrails: %s is over %s bytes, so the content scan did not read it; check it for secrets and machine-specific paths yourself.\n' "$1" "$MAX_BYTES" >&2
}

content_scan() {
  local result=$1
  if ((gl_available)) && [[ "$CHECKS_MODE" == pre-commit ]] && ((${#other_parents[@]} == 0 && ${#scan_ids[@]} == 0)); then
    gl_content_scan "$result"
    return $?
  fi
  if [[ "$CHECKS_MODE" == pre-commit || "$CHECKS_MODE" == worktree ]]; then
    checks_changed_lines
    checks_changed_lines --skip-reindent "$CHECKS_TMP/path-ranges"
  fi
  content_scan_fallback "$result"
}

content_scan_fallback() {
  local result=$1 i f s sink text p
  shift
  local -a only_keys=("$@")
  paths=()
  labels=()
  keeps=()
  psizes=()
  rm -rf "$CHECKS_TMP/scan" "$CHECKS_TMP/nul" "$CHECKS_TMP/hpp"
  mkdir "$CHECKS_TMP/scan" "$CHECKS_TMP/nul" "$CHECKS_TMP/hpp" || scan_failed .
  if [[ "$CHECKS_MODE" == worktree ]]; then
    while IFS= read -r -d '' f; do
      [[ -f "$f" && ! -L "$f" ]] || continue
      s="$(wc -c <"$f")"
      s="${s//[[:space:]]/}"
      if ((s > MAX_BYTES)); then
        oversize_notice "$f"
        continue
      fi
      paths+=("$f")
      labels+=("$f")
      psizes+=("$s")
    done < <(checks_files --include-exact-renames)
  else
    local -a staged=() blobs=() sizes=() retyped=() tagged=() named=() staged_commits=()
    read_scan_records
    for ((i = 0; i < ${#rec_files[@]}; i++)); do
      case "${rec_modes[i]}" in
        100644 | 100755) ;;
        *) continue ;;
      esac
      f="${rec_files[i]}"
      [[ "${rec_statuses[i]}" == T ]] && retyped+=("$f")
      staged+=("$f")
      blobs+=("${rec_blobs[i]}")
      tagged+=("${rec_tags[i]}$f")
      named+=("$f${rec_commits[i]:+ (commit ${rec_commits[i]:0:12})}")
      staged_commits+=("${rec_commits[i]}")
    done
    if [[ "$CHECKS_MODE" == pre-commit ]] && ((${#retyped[@]})); then
      retyped_ranges "${retyped[@]}"
    fi
    for p in ${other_parents[@]+"${other_parents[@]}"}; do
      drop_unchanged "$p"
    done
    read_blob_sizes
    local ok_key ok_hit
    for ((i = 0; i < ${#staged[@]}; i++)); do
      ok_key="${staged_commits[i]}$tab${staged[i]}"
      if ((${#only_keys[@]})); then
        ok_hit=0
        for p in "${only_keys[@]}"; do
          if [[ "$p" == "$ok_key" ]]; then
            ok_hit=1
            break
          fi
        done
        ((ok_hit)) || continue
      fi
      s="${sizes[i]:-0}"
      if ((s > MAX_BYTES)); then
        ((${#only_keys[@]})) || oversize_notice "${named[i]}"
        continue
      fi
      paths+=("${staged[i]}")
      labels+=("${tagged[i]}")
      keeps+=("${blobs[i]}")
      psizes+=("$s")
    done
  fi

  local out="$CHECKS_TMP/findings" whole="$CHECKS_TMP/findings-whole" scanned=0
  : >"$out"
  : >"$whole"
  names=()
  shown=()
  texts=()
  sinks=()
  order=()
  load_blobs
  local -a nuls=() listed=()
  for ((i = 0; i < ${#paths[@]}; i++)); do
    f="${paths[i]}"
    if ((b_bin[i])); then
      secret_exempt "$f" && continue
      nuls+=("$i")
      printf '%s' "${b_spaced[i]}" >"$CHECKS_TMP/nul/$i.t" || scan_failed "$f"
      printf '%s' "${b_packed[i]}" >"$CHECKS_TMP/nul/$i.p" || scan_failed "$f"
    elif [[ "$f" == *[\"\\[:cntrl:]]* ]]; then
      printf '%s' "${b_packed[i]}" >"$CHECKS_TMP/scan/$i" || scan_failed "$f"
    else
      listed+=("$i")
    fi
  done
  ((${#listed[@]} == 0)) || added_only <(
    for i in "${listed[@]}"; do
      byte_count "$i"
      printf '%s\t%s\t%s\n%s\n' "$i" "${labels[i]}" "$blob_len" "${b_packed[i]}" || exit 1
    done
  )
  for ((i = 0; i < ${#paths[@]}; i++)); do
    f="${paths[i]}"
    ((b_bin[i])) && continue
    sink="$out"
    if [[ "$f" == *[\"\\[:cntrl:]]* ]]; then
      text="${b_packed[i]}"
      sink="$whole"
    else
      text=""
      [[ ! -e "$CHECKS_TMP/scan/$i" ]] || read_file text "$CHECKS_TMP/scan/$i"
    fi
    [[ "$text" == *[![:space:]]* ]] || continue
    names[scanned]="$f"
    shown[scanned]="${labels[i]}"
    texts[scanned]="$text"
    sinks[scanned]="$sink"
    order[scanned]="$i"
    scanned=$((scanned + 1))
  done

  local -a secret_args=()
  for p in "${SECRET_PATTERNS[@]}"; do
    secret_args+=(-e "$p")
  done
  hits=()
  local -a nul_hits=()
  if ((scanned || ${#nuls[@]})); then
    : >"$CHECKS_TMP/secret-hits" || scan_failed .
    LC_ALL=C command grep -rlE "${secret_args[@]}" -- "$CHECKS_TMP/scan" "$CHECKS_TMP/nul" >"$CHECKS_TMP/secret-hits" 2>/dev/null
    if (($? > 1)); then
      for ((i = 0; i < ${#paths[@]}; i++)); do
        hits[i]=1
      done
      for i in ${nuls[@]+"${nuls[@]}"}; do
        nul_hits[i]=1
      done
    else
      while IFS= read -r p; do
        p="${p##*/}"
        if [[ "$p" =~ ^[0-9]+$ ]]; then
          hits[p]=1
        elif [[ "$p" =~ ^([0-9]+)\.[tp]$ ]]; then
          nul_hits[BASH_REMATCH[1]]=1
        fi
      done <"$CHECKS_TMP/secret-hits"
    fi
  fi
  for i in ${nuls[@]+"${nuls[@]}"}; do
    [[ -n "${nul_hits[i]:-}" ]] || continue
    {
      secrets::scan_text "${b_spaced[i]}"
      echo --
      secrets::scan_text "${b_packed[i]}"
    } | awk '$0 == "--" { p2 = 1; next }
      { l = $0; sub(/ \(line [0-9,]*\)$/, "", l) }
      p2 && (l in seen) { next }
      !p2 { seen[l] } { print }' | secret_findings "${labels[i]}" "$i" 3>>"$whole" >>"$whole"
  done
  for ((i = 0; i < scanned; i++)); do
    [[ -n "${hits[order[i]]:-}" ]] || continue
    secret_exempt "${names[i]}" && continue
    secrets::scan_text "${texts[i]}" | secret_findings "${shown[i]}" "${order[i]}" 3>>"$whole" >>"${sinks[i]}"
  done

  local n label
  local -a judged=()
  for ((i = 0; i < scanned; i++)); do
    path_exempt "${names[i]}" && continue
    hpp::prefilter "${texts[i]}" "$scan_root"
    case $HPP_GATE in
      clean) ;;
      scan)
        printf '%s' "${texts[i]}" >"$CHECKS_TMP/hpp/$i" || scan_failed "${names[i]}"
        judged+=("$i" "$PWD/${names[i]}")
        ;;
      *) hpp_judge "$i" ;;
    esac
  done
  if ((${#judged[@]})); then
    hpp::scan_files "$scan_root" "$CHECKS_TMP/hpp" "${judged[@]}" >"$CHECKS_TMP/hpp-rows" ||
      printf 'guardrails: the machine-specific path scan exited %s\n' "$?" >>"$scan_error"
    while IFS="$tab" read -r i n label; do
      printf '%s\t1\t%s:%s: machine-specific path (%s)\n' "${order[i]}" "${shown[i]}" "$n" "$label" >>"${sinks[i]}"
    done <"$CHECKS_TMP/hpp-rows"
  fi

  if [[ -f "$out" && -r "$out" && ! -s "$out" &&
    -f "$whole" && -r "$whole" && ! -s "$whole" &&
    ! -e "$scan_error" && ! -e "$CHECKS_TMP/tool-failed" ]]; then
    checks_filter_findings <"$out" >"$result" || scan_failed .
    checks_filter_findings "$CHECKS_TMP/path-ranges" <"$whole" >>"$result" || scan_failed .
    return 0
  fi

  {
    awk -F "$tab" '$2 != 1' "$out" | untag - | checks_filter_findings
    awk -F "$tab" '$2 == 1' "$out" | untag - | checks_filter_findings "$CHECKS_TMP/path-ranges"
    untag "$whole"
  } | sort -t: -k1,1 -k2,2n | scan_tool uniq >"$result"
}

read_scan_records() {
  local meta f old rest tag="" commit="$scan_commit" k=0
  rec_files=() rec_olds=() rec_statuses=() rec_modes=() rec_blobs=() rec_commits=() rec_tags=()
  while IFS= read -r -d '' meta; do
    case "$meta" in
      :* | $'\n':*) meta="${meta#$'\n'}" ;;
      '' | $'\n') continue ;;
      *)
        while ((k < ${#scan_ids[@]})) && [[ "${scan_ids[k]}" != "$meta" ]]; do k=$((k + 1)); done
        ((k < ${#scan_ids[@]})) || checks_tool_failed git 1 'matching a listed commit to the pushed commits'
        printf -v tag '%06d/' "$((k + 1))"
        commit="$meta"
        continue
        ;;
    esac
    IFS= read -r -d '' f || break
    old=""
    case "${meta##* }" in
      R* | C*)
        old="$f"
        IFS= read -r -d '' f || break
        ;;
      *) ;;
    esac
    rec_files+=("$f")
    rec_olds+=("$old")
    rec_statuses+=("${meta##* }")
    rest="${meta#* }"
    rec_modes+=("${rest%% *}")
    rest="${rest#* }"
    rest="${rest#* }"
    rec_blobs+=("${rest%% *}")
    rec_commits+=("$commit")
    rec_tags+=("$tag")
  done < <(scan_raw)
}

read_blob_sizes() {
  local s
  ((${#blobs[@]})) || return 0
  while read -r s; do
    [[ "$s" =~ ^[0-9]+$ ]] || s=0
    sizes+=("$s")
  done < <(printf '%s\n' "${blobs[@]}" | git cat-file --batch-check='%(objectsize)' 2>/dev/null)
}

scan_raw() {
  if ((${#scan_ids[@]})); then
    commits_log --format=%H --raw --no-abbrev -z
  else
    checks_diff --raw --no-abbrev -z --diff-filter=ACMRT
  fi
}

commits_log() {
  git -c core.quotePath=false log --no-walk=unsorted --stdin --root --no-show-signature --no-color --no-ext-diff --no-textconv \
    --diff-filter=ACMRT "$@" <"$CHECKS_TMP/scan-ids" 2>/dev/null
}

checks_diff() {
  case "$CHECKS_MODE" in
    pre-commit) git -c core.quotePath=false diff --cached --no-color --no-ext-diff --no-textconv "$@" -- ;;
    worktree)
      local base=HEAD
      git rev-parse --verify --quiet HEAD >/dev/null 2>&1 || base="$CHECKS_EMPTY_TREE"
      git -c core.quotePath=false diff "$base" --no-color --no-ext-diff --no-textconv "$@" --
      ;;
    pre-push)
      local b l s rc=0
      while read -r b l; do
        git -c core.quotePath=false diff "$b" "$l" --no-color --no-ext-diff --no-textconv "$@" --
        s=$?
        ((rc)) || rc=$s
      done <"$CHECKS_TMP/push-ranges"
      return "$rc"
      ;;
    *) return 1 ;;
  esac
}

scan_hunk_awk='
  function bare(s) { s = substr(s, 2); sub(/^[[:space:]]+/, "", s); sub(/[[:space:]]+$/, "", s); return s }
  function in_hunk(row, c) {
    if (left <= 0 && right <= 0) return 0
    c = substr(row, 1, 1)
    if (c == " ") { left--; right--; line++; return 1 }
    if (c == "-") { left--; gone[bare(row)]++; return 1 }
    if (c == "+") { right--; if (path != "") { na++; at[na] = line; key[na] = bare(row) } line++; return 1 }
    return c == "\\"
  }
  function open_hunk(before, after, o, n) {
    split(before, o, ",")
    left = (o[2] == "") ? 1 : o[2] + 0
    split(after, n, ",")
    line = substr(n[1], 2) + 0
    right = (n[2] == "") ? 1 : n[2] + 0
  }
'

commits_ranges() {
  : >"$CHECKS_TMP/ranges"
  : >"$CHECKS_TMP/path-ranges"
  commits_log --format=%x01%H -p -U0 --text --src-prefix=a/ --dst-prefix=b/ --inter-hunk-context=0 |
    LC_ALL=C awk -v ids="$CHECKS_TMP/scan-ids" -v all="$CHECKS_TMP/ranges" -v kept="$CHECKS_TMP/path-ranges" "$scan_hunk_awk"'
      BEGIN { while ((got = (getline l < ids)) > 0) tag[l] = sprintf("%06d/", ++count); if (got < 0) exit 2 }
      function flush(i, lo, hi, klo, khi) {
        for (i = 1; i <= na; i++) {
          if (lo && at[i] == hi + 1) hi++
          else { if (lo) printf "%s\t%d\t%d\n", path, lo, hi > all; lo = at[i]; hi = lo }
          if (gone[key[i]] > 0) { gone[key[i]]--; continue }
          if (klo && at[i] == khi + 1) { khi++; continue }
          if (klo) printf "%s\t%d\t%d\n", path, klo, khi > kept
          klo = at[i]; khi = klo
        }
        if (lo) printf "%s\t%d\t%d\n", path, lo, hi > all
        if (klo) printf "%s\t%d\t%d\n", path, klo, khi > kept
        na = 0; split("", gone)
      }
      in_hunk($0) { next }
      substr($0, 1, 1) == "\001" { flush(); path = ""; pre = tag[substr($0, 2)]; next }
      /^\+\+\+ / { flush(); path = substr($0, 5); sub(/\t$/, "", path); if (path ~ /^b\//) path = pre substr(path, 3); else path = ""; next }
      /^@@ / { open_hunk($2, $3) }
      END { flush() }'
  local -a st=("${PIPESTATUS[@]}")
  ((st[0] == 0 || st[0] == 141)) || checks_tool_failed git "${st[0]}" 'listing the changed lines'
  ((st[1] == 0)) || checks_tool_failed awk "${st[1]}" 'listing the changed lines'
}

content_scan_commits() {
  local result=$1 f k c
  shift
  scan_ids=("$@")
  other_parents=()
  printf '%s\n' "$@" >"$CHECKS_TMP/scan-ids" || scan_failed .
  if ((gl_available)); then
    gl_content_scan "$CHECKS_TMP/scan-tagged"
  else
    commits_ranges
    content_scan_fallback "$CHECKS_TMP/scan-tagged"
  fi
  scan_ids=()
  while IFS= read -r f; do
    if [[ "$f" =~ ^([0-9]{6})/(.*)$ ]]; then
      k=$((10#${BASH_REMATCH[1]}))
      c="${!k}"
      printf '%s (commit %s)\n' "${BASH_REMATCH[2]}" "${c:0:12}"
    else
      printf '%s\n' "$f"
    fi
  done <"$CHECKS_TMP/scan-tagged" >"$result"
}

parent_diff() {
  local p=$1 tip
  shift
  if [[ "$CHECKS_MODE" == pre-push ]]; then
    read -r _ tip <"$CHECKS_TMP/push-ranges"
    git -c core.quotePath=false diff --no-ext-diff --no-textconv "$p" "$tip" "$@"
  else
    git -c core.quotePath=false diff --no-ext-diff --no-textconv --cached "$p" "$@"
  fi
}

drop_unchanged() {
  local LC_ALL=C f differ=$'\n' i
  local -a kept=() kept_tagged=() kept_named=() kept_blobs=()
  ((${#staged[@]})) || return 0
  parent_diff "$1" --raw --no-abbrev --no-renames -z -- >"$CHECKS_TMP/parent-diff" 2>/dev/null || return 0
  while IFS= read -r -d '' _ && IFS= read -r -d '' f; do
    differ+="$f"$'\n'
  done <"$CHECKS_TMP/parent-diff" || return 0
  for ((i = 0; i < ${#staged[@]}; i++)); do
    f="${staged[i]}"
    if [[ "$f" == *$'\n'* ]]; then
      GIT_LITERAL_PATHSPECS=1 parent_diff "$1" --quiet --no-renames -- "$f" 2>/dev/null && continue
    else
      [[ "$differ" == *$'\n'"$f"$'\n'* ]] || continue
    fi
    kept+=("$f")
    kept_tagged+=("${tagged[i]}")
    kept_named+=("${named[i]}")
    kept_blobs+=("${blobs[i]}")
  done
  staged=(${kept[@]+"${kept[@]}"})
  tagged=(${kept_tagged[@]+"${kept_tagged[@]}"})
  named=(${kept_named[@]+"${kept_named[@]}"})
  blobs=(${kept_blobs[@]+"${kept_blobs[@]}"})
}

content_report() {
  local verb
  verb="$(checks_git_verb)"
  if [[ -e "$scan_error" ]]; then
    cat "$1" "$scan_error" >&2
    printf 'guardrails: the content scan did not finish, so this change was not fully scanned; fix the tool failure named above, then %s again.\n' "$verb" >&2
    exit 1
  fi
  [[ -s "$1" ]] || exit 0
  cat "$1" >&2
  printf 'guardrails: remove the secrets or machine-specific paths above from %s, then %s again.\n' "$2" "$verb" >&2
  exit 1
}
