# shellcheck shell=bash disable=SC2154 # CHECKS_TMP, CHECKS_EMPTY_TREE, HPP_UPPER, HPP_LOWER, MAX_BYTES, scan_root, scan_error, scan_commit, scan_ids, tab, gitleaks_cfg_base come from content-scan.sh

gl_toml_re2_literal() {
  local s="$1"
  s="${s//\\E/\\E\\\\E\\Q}"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  printf '%s' "$s"
}

gl_write_config() {
  local gl_ver
  gl_ver="$(git version 2>/dev/null)" || return 1
  if [[ "$gl_ver" =~ ([0-9]+)\.([0-9]+) ]]; then
    if ((BASH_REMATCH[1] < 2 || (BASH_REMATCH[1] == 2 && BASH_REMATCH[2] < 40))); then
      return 1
    fi
  else
    return 1
  fi
  local cfg="$CHECKS_TMP/gitleaks.toml"
  [[ -f "$gitleaks_cfg_base" ]] || {
    printf 'guardrails: gitleaks config missing at %s\n' "$gitleaks_cfg_base" >>"$scan_error"
    return 1
  }
  cp "$gitleaks_cfg_base" "$cfg" 2>/dev/null || scan_failed "$cfg"
  if [[ -n "$scan_root" ]]; then
    local candidate parts="" esc base base_esc i
    hpp::_root_candidates "$scan_root"
    for candidate in ${HPP_ROOT_CANDIDATES[@]+"${HPP_ROOT_CANDIDATES[@]}"}; do
      esc="$(gl_toml_re2_literal "$candidate")"
      [[ -z "$parts" ]] || parts+="|"
      parts+="\\\\Q${esc}\\\\E"
    done
    if [[ -n "$parts" ]]; then
      base="${scan_root//\\//}"
      base="${base%/}"
      base="${base##*/}"
      {
        printf '\n[[rules]]\n'
        printf 'id = "path-machine-repo"\n'
        printf 'description = "Machine-specific repo path detected"\n'
        printf 'regex = "(?i)(?:%s)"\n' "$parts"
        if [[ -n "$base" && "$base" != *[$'\n\r\"\\']* ]]; then
          base_esc="$base"
          [[ $base_esc == *[[:upper:]]* ]] && for ((i = 0; i < 26; i++)); do
            base_esc=${base_esc//${HPP_UPPER:i:1}/${HPP_LOWER:i:1}}
          done
          printf 'keywords = ["%s"]\n' "$base_esc"
        fi
      } >>"$cfg" || scan_failed "$cfg"
    fi
  fi
  printf '%s' '{{- range .}}{{.Commit}}{{"\x1f"}}{{.RuleID}}{{"\x1f"}}{{.Description}}{{"\x1f"}}{{.StartLine}}{{"\x1f"}}{{.File}}{{"\x00"}}{{end}}' \
    >"$CHECKS_TMP/gl.tmpl" || scan_failed .
  mkdir -p "$CHECKS_TMP/gl-empty" || scan_failed .
  : >"$CHECKS_TMP/gl-empty-attr" || scan_failed .
  local gl_d
  local -a gl_dirs=()
  while IFS= read -r gl_d; do
    gl_dirs+=("$gl_d")
  done < <(git rev-parse --path-format=absolute --git-dir --git-common-dir 2>/dev/null)
  ((${#gl_dirs[@]} >= 2)) || scan_failed .
  gl_git_dir="${gl_dirs[0]}"
  if [[ -s "${gl_dirs[1]}/info/attributes" ]] && grep -q '^[[:space:]]*[^#[:space:]]' "${gl_dirs[1]}/info/attributes" 2>/dev/null; then
    return 1
  fi
  gl_index_file="${GIT_INDEX_FILE:-}"
  if [[ -n "$gl_index_file" ]]; then
    case "$gl_index_file" in
      /* | [A-Za-z]:/* | [A-Za-z]:\\*) ;;
      *) gl_index_file="$PWD/$gl_index_file" ;;
    esac
  fi
  gl_work_tree="${GIT_WORK_TREE:-}"
  if [[ -n "$gl_work_tree" ]]; then
    case "$gl_work_tree" in
      /* | [A-Za-z]:/* | [A-Za-z]:\\*) ;;
      *) gl_work_tree="$PWD/$gl_work_tree" ;;
    esac
  fi
  if command -v cygpath >/dev/null 2>&1; then
    gl_tmp_native="$(cygpath -m "$CHECKS_TMP")"
    gl_git_dir="$(cygpath -m "$gl_git_dir")"
    [[ -z "$gl_index_file" ]] || gl_index_file="$(cygpath -m "$gl_index_file")"
    [[ -z "$gl_work_tree" ]] || gl_work_tree="$(cygpath -m "$gl_work_tree")"
  else
    gl_tmp_native="$CHECKS_TMP"
  fi
  local attr_esc="${gl_tmp_native//\'/\'\\\'\'}/gl-empty-attr"
  gl_git_cfg="'color.ui=false' 'color.diff=false' 'diff.noprefix=false' 'diff.mnemonicPrefix=false' 'diff.srcPrefix=a/' 'diff.dstPrefix=b/' 'diff.relative=false' 'diff.external=' 'diff.suppressBlankEmpty=false' 'diff.submodule=short' 'log.abbrevCommit=false' 'log.showSignature=false' 'log.decorate=false' 'log.mailmap=false' 'log.follow=false' 'format.pretty=medium' 'core.attributesFile=${attr_esc}' 'attr.tree=${CHECKS_EMPTY_TREE}'"
}

gl_run_gitleaks() {
  local gl_cfg="${GIT_CONFIG_PARAMETERS:+${GIT_CONFIG_PARAMETERS} }${gl_git_cfg}"
  if [[ -n "$gl_index_file" && -n "$gl_work_tree" ]]; then
    GIT_DIR="$gl_git_dir" GIT_INDEX_FILE="$gl_index_file" GIT_WORK_TREE="$gl_work_tree" \
      GIT_ATTR_SOURCE="$CHECKS_EMPTY_TREE" GIT_CONFIG_PARAMETERS="$gl_cfg" command gitleaks "$@"
  elif [[ -n "$gl_index_file" ]]; then
    GIT_DIR="$gl_git_dir" GIT_INDEX_FILE="$gl_index_file" \
      GIT_ATTR_SOURCE="$CHECKS_EMPTY_TREE" GIT_CONFIG_PARAMETERS="$gl_cfg" command gitleaks "$@"
  elif [[ -n "$gl_work_tree" ]]; then
    GIT_DIR="$gl_git_dir" GIT_WORK_TREE="$gl_work_tree" \
      GIT_ATTR_SOURCE="$CHECKS_EMPTY_TREE" GIT_CONFIG_PARAMETERS="$gl_cfg" command gitleaks "$@"
  else
    GIT_DIR="$gl_git_dir" \
      GIT_ATTR_SOURCE="$CHECKS_EMPTY_TREE" GIT_CONFIG_PARAMETERS="$gl_cfg" command gitleaks "$@"
  fi
}

gl_non_reindent_ranges() {
  local commit="$1" file="$2" old_file="${3:-}"
  local -a pspecs=("$file")
  [[ -z "$old_file" ]] || pspecs=("$old_file" "$file")
  {
    if [[ -n "$commit" ]]; then
      GIT_ATTR_SOURCE="$CHECKS_EMPTY_TREE" GIT_LITERAL_PATHSPECS=1 git -c core.quotePath=false \
        -c "core.attributesFile=$gl_tmp_native/gl-empty-attr" show --format= --root --no-show-signature \
        --no-color --no-ext-diff --no-textconv -U0 --text --src-prefix=a/ --dst-prefix=b/ --inter-hunk-context=0 \
        "$commit" -- "${pspecs[@]}" 2>/dev/null
    else
      GIT_ATTR_SOURCE="$CHECKS_EMPTY_TREE" GIT_LITERAL_PATHSPECS=1 git -c core.quotePath=false \
        -c "core.attributesFile=$gl_tmp_native/gl-empty-attr" diff --cached --no-color --no-ext-diff --no-textconv \
        -U0 --text --src-prefix=a/ --dst-prefix=b/ --inter-hunk-context=0 -- "${pspecs[@]}" 2>/dev/null
    fi
  } | GL_WANT="b/$file" LC_ALL=C awk '
    BEGIN { want = ENVIRON["GL_WANT"] }
    function bare(s) { s = substr(s, 2); sub(/^[[:space:]]+/, "", s); sub(/[[:space:]]+$/, "", s); return s }
    function flush(i, lo, hi) {
      for (i = 1; i <= na; i++) {
        if (gone[key[i]] > 0) { gone[key[i]]--; continue }
        if (lo && at[i] == hi + 1) { hi++; continue }
        if (lo) print lo, hi
        lo = at[i]; hi = lo
      }
      if (lo) print lo, hi
      na = 0; split("", gone)
    }
    left > 0 || right > 0 {
      c = substr($0, 1, 1)
      if (c == " ") { left--; right--; line++; next }
      if (c == "-") { left--; gone[bare($0)]++; next }
      if (c == "+") { right--; if (match_file) { na++; at[na] = line; key[na] = bare($0) } line++; next }
      if (c == "\\") next
    }
    /^\+\+\+ / {
      flush()
      p = substr($0, 5); sub(/\t$/, "", p)
      match_file = (p == want)
      next
    }
    /^@@ / {
      split($2, o, ","); left = (o[2] == "") ? 1 : o[2] + 0
      split($3, n, ","); line = substr(n[1], 2) + 0; right = (n[2] == "") ? 1 : n[2] + 0
    }
    END { flush() }'
  local -a st=("${PIPESTATUS[@]}")
  if ((st[0] != 0 && st[0] != 141)); then
    checks_tool_failed git "${st[0]}" "checking reindented lines in $file"
    printf 'guardrails: git exited %s while checking reindented lines in %s\n' "${st[0]}" "$file" >>"$scan_error"
  fi
  if ((st[1] != 0)); then
    checks_tool_failed awk "${st[1]}" "checking reindented lines in $file"
    printf 'guardrails: awk exited %s while checking reindented lines in %s\n' "${st[1]}" "$file" >>"$scan_error"
  fi
}

gl_line_in_ranges() {
  local line="$1" ranges="$2" lo hi
  while read -r lo hi; do
    [[ -n "$lo" ]] || continue
    ((line >= lo && line <= hi)) && return 0
  done <<<"$ranges"
  return 1
}

gl_has_non_ascii() {
  local LC_ALL=C
  [[ "$1" == *[^$'\x01'-$'\x7f']* ]]
}

gl_content_scan() {
  local result="$1"
  local -a staged=() blobs=() sizes=() named=() commits=() tags=() fb_flags=() fb_keep_keys=() ren_keys=() ren_olds=()
  local rs=$'\x1e' us=$'\x1f' reg_ok_set=$'\x1e' fb_key_set=$'\x1e' skip_set=$'\x1e' commit_tags=" "
  local meta rest f old_f tag="" commit="$scan_commit" k=0 i s st_code has_gl_work=0 has_fb=0

  if ((${#scan_ids[@]})); then
    local ctag
    for ((i = 0; i < ${#scan_ids[@]}; i++)); do
      printf -v ctag '%06d/' "$((i + 1))"
      commit_tags+="${scan_ids[i]}=$ctag "
    done
  fi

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
    old_f=""
    st_code="${meta##* }"
    case "$st_code" in
      R* | C*)
        old_f="$f"
        IFS= read -r -d '' f || break
        ;;
      *) ;;
    esac
    rest="${meta#* }"
    case "${rest%% *}" in
      100644 | 100755) ;;
      *)
        skip_set+="$commit$tab$f$rs"
        continue
        ;;
    esac
    rest="${rest#* }"
    rest="${rest#* }"
    staged+=("$f")
    blobs+=("${rest%% *}")
    commits+=("$commit")
    tags+=("$tag")
    named+=("$f${commit:+ (commit ${commit:0:12})}")
    if [[ -n "$old_f" ]]; then
      ren_keys+=("$commit$tab$f")
      ren_olds+=("$old_f")
    fi
    if [[ "$st_code" == T || "$f" == *[\"\\[:cntrl:]]* ]] || gl_has_non_ascii "$f"; then
      fb_flags+=(1)
    else
      fb_flags+=(0)
    fi
  done < <(scan_raw)

  if ((${#blobs[@]})); then
    while read -r s; do
      sizes+=("$s")
    done < <(printf '%s\n' "${blobs[@]}" | git cat-file --batch-check='%(objectsize)' 2>/dev/null)
  fi

  local -a ok_idx=()
  for ((i = 0; i < ${#staged[@]}; i++)); do
    s="${sizes[i]:-0}"
    [[ "$s" =~ ^[0-9]+$ ]] || s=0
    f="${staged[i]}"
    commit="${commits[i]}"
    if ((s > MAX_BYTES)); then
      oversize_notice "${named[i]}"
      skip_set+="$commit$tab$f$rs"
      continue
    fi
    ok_idx+=("$i")
    if ((fb_flags[i])); then
      fb_keep_keys+=("$commit$tab$f")
      fb_key_set+="$commit$tab$f$rs"
      has_fb=1
    else
      reg_ok_set+="$commit$tab$f$rs"
    fi
  done

  if ((${#ok_idx[@]} == 0)); then
    : >"$result"
    return 0
  fi

  local ns_rec ns_commit="$scan_commit" ns_path ns_key
  local ns_cfg="${GIT_CONFIG_PARAMETERS:+${GIT_CONFIG_PARAMETERS} }${gl_git_cfg}"
  while IFS= read -r -d '' ns_rec; do
    while [[ "$ns_rec" == $'\n'* ]]; do ns_rec="${ns_rec#$'\n'}"; done
    [[ -n "$ns_rec" ]] || continue
    if [[ "$ns_rec" == $'\x01'* ]]; then
      ns_commit="${ns_rec#$'\x01'}"
      continue
    fi
    if [[ "$ns_rec" == "-$tab-$tab" ]]; then
      IFS= read -r -d '' _ || break
      IFS= read -r -d '' ns_path || break
      ns_key="$ns_commit$tab$ns_path"
      if [[ "$reg_ok_set" == *"$rs$ns_key$rs"* && "$fb_key_set" != *"$rs$ns_key$rs"* ]]; then
        fb_key_set+="$ns_key$rs"
        fb_keep_keys+=("$ns_key")
        has_fb=1
      fi
    elif [[ "$ns_rec" == "-$tab-$tab"* ]]; then
      ns_path="${ns_rec#-"$tab"-"$tab"}"
      ns_key="$ns_commit$tab$ns_path"
      if [[ "$reg_ok_set" == *"$rs$ns_key$rs"* && "$fb_key_set" != *"$rs$ns_key$rs"* ]]; then
        fb_key_set+="$ns_key$rs"
        fb_keep_keys+=("$ns_key")
        has_fb=1
      fi
    elif [[ "$ns_rec" == *"$tab"* ]]; then
      local tail="${ns_rec#*"$tab"}"
      if [[ "$tail" == *"$tab" ]]; then
        IFS= read -r -d '' _ || break
        IFS= read -r -d '' _ || break
      fi
    fi
  done < <(
    if ((${#scan_ids[@]})); then
      GIT_ATTR_SOURCE="$CHECKS_EMPTY_TREE" GIT_CONFIG_PARAMETERS="$ns_cfg" commits_log --format=%x01%H --numstat --no-textconv -z
    else
      GIT_ATTR_SOURCE="$CHECKS_EMPTY_TREE" GIT_CONFIG_PARAMETERS="$ns_cfg" checks_diff --numstat --no-textconv -z --diff-filter=ACMRT
    fi
  )

  for i in "${ok_idx[@]}"; do
    ((fb_flags[i])) && continue
    f="${staged[i]}"
    commit="${commits[i]}"
    if [[ "$fb_key_set" != *"$rs$commit$tab$f$rs"* ]]; then
      has_gl_work=1
      break
    fi
  done

  local gl_out="$CHECKS_TMP/gl.out" gl_err="$CHECKS_TMP/gl.err"
  local raw_findings="$CHECKS_TMP/gl-findings" fb_findings="$CHECKS_TMP/fb-findings"
  : >"$raw_findings"
  : >"$fb_findings"

  if ((has_gl_work)); then
    local gl_rc=0
    : >"$gl_out"
    : >"$gl_err"
    if ((${#scan_ids[@]})); then
      local gl_off=0 gl_chunk_rc
      local -a gl_batch=()
      while ((gl_off < ${#scan_ids[@]})); do
        gl_batch=("${scan_ids[@]:gl_off:100}")
        gl_chunk_rc=0
        : >"$CHECKS_TMP/gl.chunk"
        gl_run_gitleaks git --log-opts="--no-color --no-textconv --no-ext-diff --no-walk=unsorted --root ${gl_batch[*]} --" \
          --no-banner --log-level error --ignore-gitleaks-allow --max-decode-depth 0 \
          -i "$gl_tmp_native/gl-empty" --exit-code 99 -c "$gl_tmp_native/gitleaks.toml" -f template \
          --report-template "$gl_tmp_native/gl.tmpl" -r "$gl_tmp_native/gl.chunk" \
          "$gl_tmp_native/gl-empty" >/dev/null 2>>"$gl_err" || gl_chunk_rc=$?
        if ((gl_chunk_rc != 0 && gl_chunk_rc != 99)); then
          gl_rc=$gl_chunk_rc
          break
        fi
        if ((gl_chunk_rc == 99)); then
          gl_rc=99
          cat "$CHECKS_TMP/gl.chunk" >>"$gl_out" || scan_failed .
        fi
        gl_off=$((gl_off + 100))
      done
    else
      gl_run_gitleaks git --staged \
        --no-banner --log-level error --ignore-gitleaks-allow --max-decode-depth 0 \
        -i "$gl_tmp_native/gl-empty" --exit-code 99 -c "$gl_tmp_native/gitleaks.toml" -f template \
        --report-template "$gl_tmp_native/gl.tmpl" -r "$gl_tmp_native/gl.out" \
        "$gl_tmp_native/gl-empty" >/dev/null 2>"$gl_err" || gl_rc=$?
    fi

    if ((gl_rc != 0 && gl_rc != 99)); then
      printf 'guardrails: gitleaks exited %s during the content scan\n' "$gl_rc" >>"$scan_error"
      [[ ! -s "$gl_err" ]] || cat "$gl_err" >>"$scan_error"
    elif ((gl_rc == 99)); then
      local -a rc_keys=() rc_vals=()
      local gl_buckets="$CHECKS_TMP/gl-buckets"
      : >"$gl_buckets"
      local rec gc grid gdesc gline gfile gkey gkind gtag rc_hit rc_i ren_old ren_i
      while IFS= read -r -d '' rec; do
        [[ -n "$rec" ]] || continue
        gc="${rec%%"$us"*}"
        rec="${rec#*"$us"}"
        grid="${rec%%"$us"*}"
        rec="${rec#*"$us"}"
        gdesc="${rec%%"$us"*}"
        rec="${rec#*"$us"}"
        gline="${rec%%"$us"*}"
        gfile="${rec#*"$us"}"
        if ((! ${#scan_ids[@]})); then
          gc=""
          gtag=""
        else
          if [[ "$commit_tags" != *" $gc="* ]]; then
            case "$grid" in
              secret-* | path-*)
                printf 'guardrails: unattributable gitleaks finding for %s (%s)\n' "$gfile" "$grid" >>"$scan_error"
                ;;
              *) ;;
            esac
            continue
          fi
          gtag="${commit_tags#*" $gc="}"
          gtag="${gtag%% *}"
        fi
        gkey="$gc$tab$gfile"
        [[ "$fb_key_set" != *"$rs$gkey$rs"* && "$skip_set" != *"$rs$gkey$rs"* ]] || continue
        if [[ "$reg_ok_set" != *"$rs$gkey$rs"* ]]; then
          local fb_i fb_hit=0
          for ((fb_i = 0; fb_i < ${#fb_keep_keys[@]}; fb_i++)); do
            if [[ "${fb_keep_keys[fb_i]}" == "$gkey" ]]; then
              fb_hit=1
              break
            fi
          done
          ((fb_hit)) && continue
          case "$grid" in
            secret-* | path-*)
              printf 'guardrails: unattributable gitleaks finding for %s (%s)\n' "$gfile" "$grid" >>"$scan_error"
              ;;
            *) ;;
          esac
          continue
        fi
        case "$grid" in
          secret-*)
            secret_exempt "$gfile" && continue
            gkind=0
            ;;
          path-*)
            path_exempt "$gfile" && continue
            rc_hit=-1
            for ((rc_i = 0; rc_i < ${#rc_keys[@]}; rc_i++)); do
              if [[ "${rc_keys[rc_i]}" == "$gkey" ]]; then
                rc_hit=$rc_i
                break
              fi
            done
            if ((rc_hit < 0)); then
              rc_hit=${#rc_keys[@]}
              rc_keys[rc_hit]="$gkey"
              ren_old=""
              for ((ren_i = 0; ren_i < ${#ren_keys[@]}; ren_i++)); do
                if [[ "${ren_keys[ren_i]}" == "$gkey" ]]; then
                  ren_old="${ren_olds[ren_i]}"
                  break
                fi
              done
              rc_vals[rc_hit]="$(gl_non_reindent_ranges "$gc" "$gfile" "$ren_old")"
            fi
            gl_line_in_ranges "$gline" "${rc_vals[rc_hit]}" || continue
            gkind=1
            ;;
          *) continue ;;
        esac
        printf '%s%s%s%s%s%s%s%s%s\n' "$gtag" "$us" "$gkind" "$us" "$gdesc" "$us" "$gfile" "$us" "$gline" >>"$gl_buckets"
      done <"$gl_out"

      if [[ -s "$gl_buckets" ]]; then
        LC_ALL=C sort -t "$us" -k1,1 -k2,2 -k3,3 -k4,4 -k5,5n -u "$gl_buckets" |
          LC_ALL=C awk -F "$us" '
            {
              k = $1 FS $2 FS $3 FS $4
              if (++c[k] > 3) next
              if ($2 == 0) printf "%s%s:%s: secret or credential pattern: %s\n", $1, $4, $5, $3
              else printf "%s%s:%s: machine-specific path (%s)\n", $1, $4, $5, $3
            }' >>"$raw_findings"
      fi
    fi
  fi

  if ((has_fb)); then
    if ((${#scan_ids[@]})); then
      commits_ranges
    else
      checks_changed_lines
      checks_changed_lines --skip-reindent "$CHECKS_TMP/path-ranges"
    fi
    content_scan_fallback "$fb_findings" "${fb_keep_keys[@]}"
  fi

  if [[ ! -s "$raw_findings" && ! -s "$fb_findings" && ! -e "$scan_error" && ! -e "$CHECKS_TMP/tool-failed" ]]; then
    : >"$result"
    return 0
  fi

  cat "$raw_findings" "$fb_findings" | sort -t: -k1,1 -k2,2n | scan_tool uniq >"$result"
}
