# shellcheck shell=bash disable=SC2154 # outside-limit: content-scan.sh, which sources this file, and the entry that sources content-scan.sh set the variables that this file reads

find_part non_reindent_ranges_awk non-reindent-ranges.awk git-hooks
require_scan_program "$non_reindent_ranges_awk" || return 1

gl_toml_re2_literal() {
  local s="$1"
  s="${s//\\E/\\E\\\\E\\Q}"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  printf '%s' "$s"
}

gl_absolute_to() {
  case "$2" in
    '' | /* | [A-Za-z]:/* | [A-Za-z]:\\*) printf -v "$1" '%s' "$2" ;;
    *) printf -v "$1" '%s' "$PWD/$2" ;;
  esac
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
  local rules
  read_file rules "$gitleaks_cfg_base"
  if [[ -z "$rules" ]] || ! printf '%s' "$rules" >"$cfg"; then scan_failed "$cfg"; fi
  if [[ -n "$scan_root" ]]; then
    local candidate parts="" esc base
    hpp::_root_candidates "$scan_root"
    for candidate in ${HPP_ROOT_CANDIDATES[@]+"${HPP_ROOT_CANDIDATES[@]}"}; do
      esc="$(gl_toml_re2_literal "$candidate")"
      [[ -z "$parts" ]] || parts+="|"
      parts+="\\\\Q${esc}\\\\E"
    done
    if [[ -n "$parts" ]]; then
      hpp::_root_name_to base "$scan_root"
      {
        printf '\n[[rules]]\n'
        printf 'id = "path-machine-repo"\n'
        printf 'description = "Machine-specific repo path detected"\n'
        printf 'regex = "(?i)(?:%s)"\n' "$parts"
        if [[ -n "$base" && "$base" != *[$'\n\r\"\\']* ]]; then
          hpp::_lowercase_to base "$base"
          printf 'keywords = ["%s"]\n' "$base"
        fi
      } >>"$cfg" || scan_failed "$cfg"
    fi
  fi
  printf '%s' '{{- range .}}{{.Commit}}{{"\x1f"}}{{.RuleID}}{{"\x1f"}}{{.Description}}{{"\x1f"}}{{.StartLine}}{{"\x1f"}}{{.File}}{{"\x00"}}{{end}}' \
    >"$CHECKS_TMP/gl.tmpl" || scan_failed .
  mkdir -p "$CHECKS_TMP/gl-empty" || scan_failed .
  : >"$CHECKS_TMP/gl-empty-attr" || scan_failed .
  checks_has_git_dirs || scan_failed .
  gl_git_dir="${CHECKS_GIT_DIRS%%$'\n'*}"
  local gl_common_dir="${CHECKS_GIT_DIRS#*$'\n'}"
  if [[ -s "$gl_common_dir/info/attributes" ]] && grep -q '^[[:space:]]*[^#[:space:]]' "$gl_common_dir/info/attributes" 2>/dev/null; then
    return 1
  fi
  gl_absolute_to gl_index_file "${GIT_INDEX_FILE:-}"
  gl_absolute_to gl_work_tree "${GIT_WORK_TREE:-}"
  gl_tmp_native="$CHECKS_TMP"
  if command -v cygpath >/dev/null 2>&1; then
    {
      read -r gl_tmp_native
      read -r gl_git_dir
      [[ -z "$gl_index_file" ]] || read -r gl_index_file
      [[ -z "$gl_work_tree" ]] || read -r gl_work_tree
    } < <(cygpath -m "$gl_tmp_native" "$gl_git_dir" ${gl_index_file:+"$gl_index_file"} ${gl_work_tree:+"$gl_work_tree"})
  fi
  local attr_esc="${gl_tmp_native//\'/\'\\\'\'}/gl-empty-attr"
  gl_git_cfg="${GIT_CONFIG_PARAMETERS:+${GIT_CONFIG_PARAMETERS} }'color.ui=false' 'color.diff=false' 'diff.noprefix=false' 'diff.mnemonicPrefix=false' 'diff.srcPrefix=a/' 'diff.dstPrefix=b/' 'diff.relative=false' 'diff.external=' 'diff.suppressBlankEmpty=false' 'diff.submodule=short' 'log.abbrevCommit=false' 'log.showSignature=false' 'log.decorate=false' 'log.mailmap=false' 'log.follow=false' 'format.pretty=medium' 'core.attributesFile=${attr_esc}' 'attr.tree=${CHECKS_EMPTY_TREE}'"
}

gl_run_gitleaks() {
  local -x GIT_DIR="$gl_git_dir" GIT_ATTR_SOURCE="$CHECKS_EMPTY_TREE" GIT_CONFIG_PARAMETERS="$gl_git_cfg"
  [[ -z "$gl_index_file" ]] || local -x GIT_INDEX_FILE="$gl_index_file"
  [[ -z "$gl_work_tree" ]] || local -x GIT_WORK_TREE="$gl_work_tree"
  command gitleaks "$@"
}

gl_reindent_check_failed() {
  local shown
  shown="$(shown_path "$3")"
  checks_tool_failed "$1" "$2" "checking reindented lines in $shown"
  printf 'guardrails: %s exited %s while checking reindented lines in %s\n' "$1" "$2" "$shown" >>"$scan_error"
}

gl_non_reindent_ranges() {
  local commit="$1" file="$2" old_file="${3:-}"
  local -a source=(diff --cached) pspecs=("$file")
  [[ -z "$commit" ]] || source=(show --format= --root --no-show-signature "$commit")
  [[ -z "$old_file" ]] || pspecs=("$old_file" "$file")
  GIT_ATTR_SOURCE="$CHECKS_EMPTY_TREE" GIT_LITERAL_PATHSPECS=1 git -c core.quotePath=false \
    -c "core.attributesFile=$gl_tmp_native/gl-empty-attr" "${source[@]}" --no-color --no-ext-diff --no-textconv \
    -U0 --text --src-prefix=a/ --dst-prefix=b/ --inter-hunk-context=0 -- "${pspecs[@]}" 2>/dev/null |
    GL_WANT="b/$file" LC_ALL=C awk -f "$non_reindent_ranges_awk"
  local -a st=("${PIPESTATUS[@]}")
  ((st[0] == 0 || st[0] == 141)) || gl_reindent_check_failed git "${st[0]}" "$file"
  ((st[1] == 0)) || gl_reindent_check_failed awk "${st[1]}" "$file"
}

gl_finding_exempt() {
  case "$1" in
    secret-*) secret_exempt "$2" ;;
    path-*) path_exempt "$2" ;;
    *) return 1 ;;
  esac
}

gl_report_unattributable() {
  printf 'guardrails: unattributable gitleaks finding for %s (%s)\n' "$(shown_path "$1")" "$2" >>"$scan_error"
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
  local -a staged=() blobs=() old_blobs=() sizes=() commits=() fb_flags=() fb_keep_keys=() ren_keys=() ren_olds=()
  local rs=$'\x1e' us=$'\x1f' reg_ok_set=$'\x1e' fb_key_set=$'\x1e' skip_set=$'\x1e' commit_tags=" "
  local f commit i s readable=0 has_gl_work=0

  if ((${#scan_ids[@]})); then
    local ctag
    for ((i = 0; i < ${#scan_ids[@]}; i++)); do
      printf -v ctag '%06d/' "$((i + 1))"
      commit_tags+="${scan_ids[i]}=$ctag "
    done
  fi

  list_changes
  while next_change --report-unmatched; do
    f="$change_path"
    commit="$change_commit"
    case "$change_mode" in
      100644 | 100755) ;;
      *)
        skip_set+="$commit$tab$f$rs"
        continue
        ;;
    esac
    old_blobs+=("$change_old_blob")
    staged+=("$f")
    blobs+=("$change_blob")
    commits+=("$commit")
    if [[ -n "$change_old_path" ]]; then
      ren_keys+=("$commit$tab$f")
      ren_olds+=("$change_old_path")
    fi
    if [[ "$change_status" == T || "$f" == *[\"\\[:cntrl:]]* ]] || gl_has_non_ascii "$f"; then
      fb_flags+=(1)
    else
      fb_flags+=(0)
      readable=1
    fi
  done <"$CHECKS_TMP/changes"

  local gl_out="$CHECKS_TMP/gl.out" gl_err="$CHECKS_TMP/gl.err" gl_run=""
  local -a gl_flags=(
    --no-banner --redact --log-level error --ignore-gitleaks-allow --max-decode-depth 0
    -i "$gl_tmp_native/gl-empty" --exit-code 99 -c "$gl_tmp_native/gitleaks.toml"
    -f template --report-template "$gl_tmp_native/gl.tmpl"
  )
  : >"$gl_out"
  : >"$gl_err"
  if ((readable && ${#scan_ids[@]} == 0)); then
    gl_run_gitleaks git --staged "${gl_flags[@]}" -r "$gl_tmp_native/gl.out" "$gl_tmp_native/gl-empty" >/dev/null 2>"$gl_err" &
    gl_run=$!
  fi

  read_blob_sizes

  local -a ok_idx=()
  for ((i = 0; i < ${#staged[@]}; i++)); do
    s="${sizes[i]:-0}"
    f="${staged[i]}"
    commit="${commits[i]}"
    if ((s > MAX_BYTES)) && ! oversize_readable "${old_blobs[i]}" "${blobs[i]}"; then
      oversize_notice "$f" "$commit" "$OVERSIZE_REASON"
      skip_set+="$commit$tab$f$rs"
      continue
    fi
    ok_idx+=("$i")
    if ((fb_flags[i])); then
      fb_keep_keys+=("$commit$tab$f")
      fb_key_set+="$commit$tab$f$rs"
    else
      reg_ok_set+="$commit$tab$f$rs"
    fi
  done

  if ((${#ok_idx[@]} == 0)); then
    [[ -z "$gl_run" ]] || wait "$gl_run"
    : >"$result"
    return 0
  fi

  local ns_rec ns_commit="$scan_commit" ns_path ns_key
  while IFS= read -r -d '' ns_rec; do
    while [[ "$ns_rec" == $'\n'* ]]; do ns_rec="${ns_rec#$'\n'}"; done
    [[ -n "$ns_rec" ]] || continue
    if [[ "$ns_rec" == $'\x01'* ]]; then
      ns_commit="${ns_rec#$'\x01'}"
      continue
    fi
    if [[ "$ns_rec" == "-$tab-$tab"* ]]; then
      ns_path="${ns_rec#-"$tab"-"$tab"}"
      if [[ -z "$ns_path" ]]; then
        IFS= read -r -d '' _ || break
        IFS= read -r -d '' ns_path || break
      fi
      ns_key="$ns_commit$tab$ns_path"
      if [[ "$reg_ok_set" == *"$rs$ns_key$rs"* && "$fb_key_set" != *"$rs$ns_key$rs"* ]]; then
        fb_key_set+="$ns_key$rs"
        fb_keep_keys+=("$ns_key")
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
      GIT_ATTR_SOURCE="$CHECKS_EMPTY_TREE" GIT_CONFIG_PARAMETERS="$gl_git_cfg" commits_log --format=%x01%H --numstat --no-textconv -z
    else
      GIT_ATTR_SOURCE="$CHECKS_EMPTY_TREE" GIT_CONFIG_PARAMETERS="$gl_git_cfg" checks_diff --numstat --no-textconv -z --diff-filter=ACMRT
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

  local gl_rc=0
  [[ -z "$gl_run" ]] || wait "$gl_run" || gl_rc=$?
  local raw_findings="$CHECKS_TMP/gl-findings" fb_findings="$CHECKS_TMP/fb-findings"
  : >"$raw_findings"
  : >"$fb_findings"

  if ((has_gl_work)); then
    if ((${#scan_ids[@]})); then
      local gl_off=0 gl_chunk_rc
      local -a gl_batch=()
      while ((gl_off < ${#scan_ids[@]})); do
        gl_batch=("${scan_ids[@]:gl_off:100}")
        gl_chunk_rc=0
        : >"$CHECKS_TMP/gl.chunk"
        gl_run_gitleaks git --log-opts="--no-color --no-textconv --no-ext-diff --no-walk=unsorted --root ${gl_batch[*]} --" \
          "${gl_flags[@]}" -r "$gl_tmp_native/gl.chunk" "$gl_tmp_native/gl-empty" >/dev/null 2>>"$gl_err" || gl_chunk_rc=$?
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
    fi

    if ((gl_rc != 0 && gl_rc != 99)); then
      printf 'guardrails: gitleaks exited %s during the content scan\n' "$gl_rc" >>"$scan_error"
      [[ ! -s "$gl_err" ]] || cat "$gl_err" >>"$scan_error"
    elif ((gl_rc == 99)); then
      local -a rc_keys=() rc_vals=()
      local gl_buckets="$CHECKS_TMP/gl-buckets"
      : >"$gl_buckets"
      local rec gc grid gdesc gline gfile gkey gkind gtag rc_hit rc_i ren_old ren_i exempt_head="" exempt_tail=""
      while IFS= read -r -d '' rec; do
        [[ -n "$rec" ]] || continue
        [[ -z "$exempt_head" || "$rec" != "$exempt_head"*"$exempt_tail" ]] || continue
        gc="${rec%%"$us"*}"
        rec="${rec#*"$us"}"
        grid="${rec%%"$us"*}"
        rec="${rec#*"$us"}"
        gdesc="${rec%%"$us"*}"
        rec="${rec#*"$us"}"
        gline="${rec%%"$us"*}"
        gfile="${rec#*"$us"}"
        [[ "$grid" == secret-* || "$grid" == path-* ]] || continue
        if ((! ${#scan_ids[@]})); then
          gc=""
          gtag=""
        else
          if [[ "$commit_tags" != *" $gc="* ]]; then
            gl_report_unattributable "$gfile" "$grid"
            continue
          fi
          gtag="${commit_tags#*" $gc="}"
          gtag="${gtag%% *}"
        fi
        gkey="$gc$tab$gfile"
        [[ "$fb_key_set" != *"$rs$gkey$rs"* && "$skip_set" != *"$rs$gkey$rs"* ]] || continue
        if [[ "$reg_ok_set" != *"$rs$gkey$rs"* ]]; then
          gl_report_unattributable "$gfile" "$grid"
          continue
        fi
        if gl_finding_exempt "$grid" "$gfile"; then
          exempt_head="$gc$us$grid$us" exempt_tail="$us$gfile"
          continue
        fi
        case "$grid" in
          secret-*)
            gkind=0
            ;;
          path-*)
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

  if ((${#fb_keep_keys[@]})); then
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
