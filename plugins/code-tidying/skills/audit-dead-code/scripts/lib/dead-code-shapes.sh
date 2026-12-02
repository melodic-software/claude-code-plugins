# shellcheck shell=bash

dc_trim_excerpt_reply() {
  local line="$1"
  line="${line//$'\r'/}"
  line="${line//$'\t'/ }"
  line="${line#"${line%%[![:space:]]*}"}"
  if ((${#line} > 120)); then
    line="${line:0:117}..."
  fi
  DC_EXCERPT="$line"
}

dc_trim_excerpt() {
  dc_trim_excerpt_reply "$1"
  printf '%s' "$DC_EXCERPT"
}

dc_shape_tier_reply() {
  case "$1" in
    py-unreachable | go-unused-unexported | unreferenced-symbol) DC_TIER='1' ;;
    ts-unused-file | ts-unused-export | ts-unused-type | ts-unused-enum-member | py-unused-symbol | \
      ts-unreferenced-symbol | unreferenced-file | cs-unreferenced-private | cs-unreferenced-symbol) DC_TIER='2' ;;
    *) DC_TIER='3' ;;
  esac
}

dc_shape_tier() {
  dc_shape_tier_reply "$1"
  printf '%s' "$DC_TIER"
}

dc_is_excluded_path() {
  case "/$1" in
    */fixtures/* | */__fixtures__/* | */testdata/* | \
      */node_modules/* | */.venv/* | */venv/* | */.git/* | \
      */dist/* | */build/* | */vendor/* | */.next/* | */__pycache__/*) return 0 ;;
    *) ;;
  esac
  return 1
}

DC_NOLANE_EXTS=" rs fs fsx vb java kt kts scala rb php c h cc cpp cxx hpp hh hxx swift lua ex exs erl hs ml mli dart pl pm zig nim clj cljs groovy vue svelte sql pyi r tf proto m mm s asm sol "

dc_lang_of_path_reply() {
  case "${1,,}" in
    *.ts | *.tsx | *.mts | *.cts | *.js | *.jsx | *.mjs | *.cjs) DC_LANG='ts' ;;
    *.py) DC_LANG='py' ;;
    *.go) DC_LANG='go' ;;
    *.sh | *.bash) DC_LANG='shell' ;;
    *.ps1 | *.psm1) DC_LANG='pwsh' ;;
    *.cs) DC_LANG='cs' ;;
    *)
      local base="${1##*/}"
      if [[ "$base" == *.* ]]; then
        base="${base,,}"
        if [[ "$DC_NOLANE_EXTS" == *" ${base##*.} "* ]]; then DC_LANG='nolane'; else DC_LANG='other'; fi
      elif [[ -f "$1" && -r "$1" ]]; then
        local line word interp=''
        local -a words
        { IFS= read -r line || true; } <"$1"
        line="${line//$'\r'/}"
        if [[ "$line" == '#!'* ]]; then
          read -ra words <<<"${line#'#!'}"
          local skip=0
          for word in ${words[@]+"${words[@]}"}; do
            if ((skip)); then
              skip=0
              continue
            fi
            case "$word" in -u | -C | --unset | --chdir) skip=1 ;; *) ;; esac
            interp="${word##*/}"
            [[ "$interp" == env || "$word" == -* || "$word" == *=* ]] || break
          done
          case "$interp" in
            sh | bash | dash | zsh | ksh) DC_LANG='shell' ;;
            '' | env) DC_LANG='other' ;;
            *) DC_LANG='nolane' ;;
          esac
        else
          DC_LANG='other'
        fi
      else
        DC_LANG='other'
      fi
      ;;
  esac
}

dc_lang_of_path() {
  dc_lang_of_path_reply "$1"
  printf '%s' "$DC_LANG"
}

dc_extract_symbol_reply() {
  local shape="$1" excerpt="$2" file="$3" rest
  case "$shape" in
    ts-unused-file | ts-unused-export | ts-unused-type | ts-unused-enum-member)
      DC_SYMBOL="$excerpt"
      ;;
    py-unused-symbol)
      if [[ "$excerpt" == *"'"*"'"* ]]; then
        rest="${excerpt#*\'}"
        DC_SYMBOL="${rest%%\'*}"
      else
        DC_SYMBOL="$excerpt"
      fi
      ;;
    go-unused-unexported)
      if [[ "$excerpt" == *'"'*'"'* ]]; then
        rest="${excerpt#*\"}"
        DC_SYMBOL="${rest%%\"*}"
      else
        DC_SYMBOL="$excerpt"
      fi
      ;;
    unreferenced-file)
      DC_SYMBOL="${file##*/}"
      ;;
    detector-drift)
      DC_SYMBOL=''
      ;;
    *)
      DC_SYMBOL="$excerpt"
      ;;
  esac
}

dc_extract_symbol() {
  dc_extract_symbol_reply "$@"
  printf '%s' "$DC_SYMBOL"
}

dc_is_py_entry() {
  local file="$1" base line first=1
  base="${file##*/}"
  [[ "$base" == "__main__.py" ]] && return 0
  [[ -f "$file" ]] || return 1
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line//$'\r'/}"
    if [[ "$first" == 1 ]]; then
      first=0
      [[ "$line" == '#!'* ]] && return 0
    fi
    case "$line" in
      *'__name__'*'__main__'*) return 0 ;;
      *) ;;
    esac
  done <"$file"
  return 1
}

dc_ref_key_ok() {
  local k="$1"
  ((${#k} >= 3)) || return 1
  [[ "$k" != *$'\n'* && "$k" != *$'\t'* ]] || return 1
  return 0
}

dc_dir_nonempty() {
  local d="$1" entry
  [[ -d "$d" ]] || return 1
  for entry in "$d"/* "$d"/.[!.]*; do
    [[ -e "$entry" ]] && return 0
  done
  return 1
}

dc_find_nonempty_node_modules() {
  local start_dir="$1" repo_root="$2"
  local dir parent
  dir="$start_dir"
  while [[ -n "$dir" ]]; do
    if dc_dir_nonempty "$dir/node_modules"; then
      printf '%s' "$dir/node_modules"
      return 0
    fi
    [[ "$dir" == "$repo_root" ]] && break
    parent="$(dirname -- "$dir")"
    [[ "$parent" == "$dir" ]] && break
    dir="$parent"
  done
  return 1
}

dc_resolve_local_binary() {
  local name="$1" start_dir="$2" repo_root="$3"
  local root_physical dir dir_physical parent candidate target link target_dir depth sub
  root_physical="$(cd -P -- "$repo_root" 2>/dev/null && pwd -P)" || return 1
  dir="$start_dir"
  while [[ -n "$dir" ]]; do
    for sub in node_modules/.bin .venv/bin venv/bin; do
      candidate="$dir/$sub/$name"
      [[ -f "$candidate" && -x "$candidate" ]] || continue
      target="$candidate"
      depth=0
      while [[ -L "$target" ]]; do
        depth=$((depth + 1))
        ((depth <= 32)) || return 1
        link="$(readlink "$target" 2>/dev/null)" || return 1
        case "$link" in
          /*) target="$link" ;;
          [A-Za-z]:[\\/]*)
            command -v cygpath >/dev/null 2>&1 || return 1
            target="$(cygpath -u "$link" 2>/dev/null)" || return 1
            ;;
          *) target="$(dirname -- "$target")/$link" ;;
        esac
      done
      if [[ -f "$target" && -x "$target" ]]; then
        target_dir="$(cd -P -- "$(dirname -- "$target")" 2>/dev/null && pwd -P)" || true
        if [[ -n "$target_dir" ]]; then
          target="$target_dir/$(basename -- "$target")"
          case "$target" in
            "$root_physical"/*)
              printf '%s' "$candidate"
              return 0
              ;;
            *) ;;
          esac
        fi
      fi
    done
    dir_physical="$(cd -P -- "$dir" 2>/dev/null && pwd -P)" || true
    if [[ -n "$dir_physical" && "$dir_physical" == "$root_physical" ]]; then
      break
    fi
    parent="$(dirname -- "$dir")"
    [[ "$parent" == "$dir" ]] && break
    dir="$parent"
  done
  return 1
}

dc_locate_binary() {
  local found
  dc_resolve_local_binary "$@" && return 0
  found="$(command -v -- "$1" 2>/dev/null)" || return 1
  printf '%s' "$found"
}

dc_binary_invocable() {
  local bin="$1"
  shift
  "$bin" "$@" >/dev/null 2>&1
}

dc_parse_vulture_line() {
  local line="${1//$'\r'/}" out_var="$2"
  local re='^(.+):([0-9]+):[[:space:]](unused|unreachable|unsatisfiable)[[:space:]](.*)$'
  local shape
  [[ $line =~ $re ]] || return 1
  case "${BASH_REMATCH[3]}" in
    unused) shape='py-unused-symbol' ;;
    *) shape='py-unreachable' ;;
  esac
  dc_trim_excerpt_reply "${BASH_REMATCH[3]} ${BASH_REMATCH[4]}"
  printf -v "$out_var" '%s\t%s\t%s\t%s' \
    "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}" "$shape" "$DC_EXCERPT"
}

dc_parse_gopls_line() {
  local line="${1//$'\r'/}" out_var="$2"
  local re='^(.+):([0-9]+):([0-9]+)(-[0-9]+)?:[[:space:]](.*)$'
  local rest name
  [[ $line =~ $re ]] || return 1
  rest="${BASH_REMATCH[5]}"
  case "$rest" in
    *"is unused"* | *"unused "*) ;;
    *) return 2 ;;
  esac
  name="${rest%% is unused*}"
  name="${name##* }"
  name="${name#\"}"
  name="${name%\"}"
  case "$name" in
    [A-Z]*) return 2 ;;
    *) ;;
  esac
  dc_trim_excerpt_reply "$rest"
  printf -v "$out_var" '%s\t%s\t%s\t%s' \
    "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}" 'go-unused-unexported' "$DC_EXCERPT"
}

dc_vulture_line_is_input_error() {
  local re='^(.+):([0-9]+):[[:space:]](.*)$'
  [[ $1 =~ $re ]]
}

dc_vulture_stderr_is_degraded() {
  local err_file="$1" line
  [[ -s "$err_file" ]] || return 1
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line//$'\r'/}"
    [[ -n "$line" ]] || continue
    dc_vulture_line_is_input_error "$line" && continue
    return 0
  done <"$err_file"
  return 1
}

dc_vulture_unparsed_inputs() {
  local err_file="$1" line
  [[ -s "$err_file" ]] || return 0
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line//$'\r'/}"
    [[ -n "$line" ]] || continue
    if dc_vulture_line_is_input_error "$line"; then
      printf '%s\n' "$line"
    fi
  done <"$err_file"
}

dc_gopls_stdout_is_degraded() {
  case "${1//$'\r'/}" in
    *"could not import"* | *"no required module provides"* | *"cannot find module"* | \
      *"missing go.sum entry"* | *"is not in std"*) return 0 ;;
    *) ;;
  esac
  return 1
}

dc_parse_knip_json() {
  awk '
  function shape_for(k) {
    if (k == "files") return "ts-unused-file"
    if (k == "exports") return "ts-unused-export"
    if (k == "types") return "ts-unused-type"
    if (k == "enumMembers") return "ts-unused-enum-member"
    return ""
  }
  function emit(k, nm, ln,   sh, f) {
    sh = shape_for(k)
    if (sh == "" || nm == "") return
    f = (k == "files") ? nm : (curfile == "" ? "-" : curfile)
    if (ln == "") ln = "0"
    printf "%s\t%s\t%s\t%s\n", f, ln, sh, nm
    emitted++
  }
  function elemstr(k, s) {
    if (k == "types") return
    emit(k, s, "")
  }
  function setfield(k, s) {
    if (k == "file") curfile = s
    else if (k == "name" || k == "symbol") oname[depth] = s
  }
  {
    L = length($0)
    for (i = 1; i <= L; i++) {
      c = substr($0, i, 1)
      if (instr) {
        if (esc) { buf = buf c; esc = 0; continue }
        if (c == "\\") { esc = 1; continue }
        if (c == "\"") { instr = 0; str = buf; have = 1; continue }
        buf = buf c
        continue
      }
      if (c ~ /^[0-9]$/) { num = num c; continue }
      if (num != "") {
        if (stack[depth] == "o" && key == "line") oline[depth] = num
        num = ""
      }
      if (c == "\"") { instr = 1; buf = ""; continue }
      if (c == ":") { if (have) { key = str; have = 0 } ; continue }
      if (c == "[") { have = 0; depth++; stack[depth] = "a"; skey[depth] = key; key = ""; continue }
      if (c == "]") {
        if (have) { if (stack[depth] == "a") elemstr(skey[depth], str); have = 0 }
        if (depth > 0) depth--
        continue
      }
      if (c == "{") {
        depth++; stack[depth] = "o"; skey[depth] = key; key = ""
        oname[depth] = ""; oline[depth] = ""
        continue
      }
      if (c == "}") {
        if (have) { setfield(key, str); have = 0 }
        if (depth > 1 && stack[depth] == "o" && stack[depth - 1] == "a" && oname[depth] != "")
          emit(skey[depth - 1], oname[depth], oline[depth])
        if (depth > 0) depth--
        continue
      }
      if (c == ",") {
        if (have) {
          if (stack[depth] == "a") elemstr(skey[depth], str)
          else setfield(key, str)
          have = 0
        }
        continue
      }
    }
  }
  END { exit(emitted > 0 ? 0 : 1) }
  '
}

dc_knip_stderr_is_degraded() {
  local err_file="$1" line
  [[ -s "$err_file" ]] || return 1
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line//$'\r'/}"
    case "$line" in
      *"ERROR:"*) return 0 ;;
      *) ;;
    esac
  done <"$err_file"
  return 1
}

dc_knip_config_module() {
  local root="$1" name
  for name in knip.config.ts knip.config.js knip.config.mjs knip.config.cjs knip.ts knip.js; do
    if [[ -f "$root/$name" ]]; then
      printf '%s' "$name"
      return 0
    fi
  done
  return 1
}

dc_symbol_defs() {
  local file="$1" lang="$2"
  local line name shape rest head num=0
  local sh_paren='^[[:space:]]*(function[[:space:]]+)?([A-Za-z_][A-Za-z0-9_:.-]*)[[:space:]]*\(\)[[:space:]]*\{'
  local sh_kw='^[[:space:]]*function[[:space:]]+([A-Za-z_][A-Za-z0-9_:.-]*)'
  local ps_kw='^[[:space:]]*[Ff]unction[[:space:]]+([A-Za-z_][A-Za-z0-9_-]*)'
  local ts_decl='^[[:space:]]*(export[[:space:]]+)?(default[[:space:]]+)?(async[[:space:]]+)?(function[*]?|class|const|let|var)[[:space:]]+([A-Za-z_$][A-Za-z0-9_$]*)'
  local cs_attrs='^[[:space:]]*(\[[^]]*\][[:space:]]*)*'
  local cs_type="${cs_attrs}(((public|internal|protected|private|static|sealed|abstract|partial|readonly|unsafe|file|new|ref)[[:space:]]+)*)(class|struct|interface|enum|record)([[:space:]]+(class|struct))?[[:space:]]+([A-Za-z_][A-Za-z0-9_]*)"
  local cs_member="${cs_attrs}(public|internal|protected|private)[[:space:]]+(.*)$"
  local cs_modifier='^(internal|protected|static|readonly|const|volatile|virtual|abstract|sealed|new|async|extern|unsafe|partial|required|event)[[:space:]]+(.*)$'
  local cs_cut='[(=;{]*'
  local cs_name='[[:space:]]([A-Za-z_][A-Za-z0-9_]*)$'
  while IFS= read -r line || [[ -n "$line" ]]; do
    num=$((num + 1))
    line="${line//$'\r'/}"
    name=""
    shape='unreferenced-symbol'
    case "$lang" in
      shell)
        if [[ $line =~ $sh_paren ]]; then
          name="${BASH_REMATCH[2]}"
        elif [[ $line =~ $sh_kw ]]; then
          name="${BASH_REMATCH[1]}"
        fi
        ;;
      ts)
        shape='ts-unreferenced-symbol'
        [[ $line =~ $ts_decl ]] && name="${BASH_REMATCH[5]}"
        ;;
      cs)
        shape='cs-unreferenced-symbol'
        if [[ $line =~ $cs_type ]]; then
          name="${BASH_REMATCH[8]}"
          case " ${BASH_REMATCH[2]}" in
            *[[:space:]]protected[[:space:]]*) ;;
            *[[:space:]]private[[:space:]]*) shape='cs-unreferenced-private' ;;
            *) ;;
          esac
        elif [[ $line =~ $cs_member ]]; then
          rest="${BASH_REMATCH[3]}"
          [[ "${BASH_REMATCH[2]}" == private ]] && shape='cs-unreferenced-private'
          case " $rest " in
            *[[:space:]]override[[:space:]]* | *[[:space:]]operator[[:space:]]*) rest='' ;;
            *) ;;
          esac
          while [[ $rest =~ $cs_modifier ]]; do
            [[ "${BASH_REMATCH[1]}" == protected ]] && shape='cs-unreferenced-symbol'
            rest="${BASH_REMATCH[2]}"
          done
          # shellcheck disable=SC2295  # cs_cut is a glob pattern on purpose
          head="${rest%%$cs_cut}"
          head="${head%"${head##*[![:space:]]}"}"
          [[ "$head" == *'>' ]] && head="${head%<*}"
          [[ $head =~ $cs_name ]] && name="${BASH_REMATCH[1]}"
        fi
        ;;
      *)
        [[ $line =~ $ps_kw ]] && name="${BASH_REMATCH[1]}"
        ;;
    esac
    [[ -n "$name" ]] || continue
    ((${#name} >= 3)) || continue
    dc_trim_excerpt_reply "$line"
    printf '%s\t%s\t%s\t%s\n' "$num" "$name" "$shape" "$DC_EXCERPT"
  done <"$file"
}

dc_emit_json() {
  local analyzers_tsv="$1" emitted_tsv="$2" uncovered_tsv="$3" notes_tsv="$4"
  local a_ran="$5" a_skip="$6" a_deg="$7" a_zero="$8" a_noman="$9"
  local cov_n="${10}" uncov_n="${11}"
  local cand_tot="${12}" cand_emit="${13}" cand_drop="${14}" cand_cap="${15}"
  local tot_files="${16}" tot_t1="${17}" tot_t2="${18}" tot_t3="${19}"
  awk -F '\t' \
    -v f1="$analyzers_tsv" -v f2="$emitted_tsv" -v f3="$uncovered_tsv" -v f4="$notes_tsv" \
    -v a_ran="$a_ran" -v a_skip="$a_skip" -v a_deg="$a_deg" -v a_zero="$a_zero" -v a_noman="$a_noman" \
    -v cov_n="$cov_n" -v uncov_n="$uncov_n" \
    -v cand_tot="$cand_tot" -v cand_emit="$cand_emit" -v cand_drop="$cand_drop" -v cand_cap="$cand_cap" \
    -v tot_files="$tot_files" -v tot_t1="$tot_t1" -v tot_t2="$tot_t2" -v tot_t3="$tot_t3" '
    function jstr(s,   out, i, n, c, code) {
      out = "\""
      n = length(s)
      for (i = 1; i <= n; i++) {
        c = substr(s, i, 1)
        if (c == "\\") out = out "\\\\"
        else if (c == "\"") out = out "\\\""
        else if (c == "\n") out = out "\\n"
        else if (c == "\r") out = out "\\r"
        else if (c == "\t") out = out "\\t"
        else {
          code = ord[c]
          if (code != "" && code < 32) out = out sprintf("\\u%04x", code)
          else out = out c
        }
      }
      return out "\""
    }
    function norm_status(st) {
      if (st == "ran") return "ok"
      if (st == "skipped" || st == "degraded") return "unavailable"
      return "skipped"
    }
    BEGIN {
      for (i = 1; i < 32; i++) ord[sprintf("%c", i)] = i
      na = 0; nf = 0; nu = 0; nn = 0
    }
    FILENAME == f1 {
      if ($1 == "") next
      na++
      a_name[na] = $1
      a_root[na] = $2
      a_state[na] = $3
      a_files[na] = $4 + 0
      a_detail[na] = $5
      next
    }
    FILENAME == f2 {
      if ($3 == "") next
      nf++
      f_path[nf] = $1
      f_line[nf] = $2 + 0
      f_shape[nf] = $3
      f_analyzer[nf] = $4
      f_root[nf] = $5
      f_symbol[nf] = ($3 == "detector-drift" && $6 == "-") ? "" : $6
      f_tier[nf] = $7 + 0
      f_excerpt[nf] = $8
      cnt[$4 SUBSEP $5]++
      next
    }
    FILENAME == f3 {
      if ($1 == "") next
      nu++
      u_path[nu] = $1
      u_reason[nu] = $2
      next
    }
    FILENAME == f4 {
      if ($0 == "") next
      nn++
      n_text[nn] = $0
      next
    }
    END {
      printf "{"
      printf "\"analyzers\":["
      for (i = 1; i <= na; i++) {
        if (i > 1) printf ","
        c_val = ((a_name[i] SUBSEP a_root[i]) in cnt) ? cnt[a_name[i] SUBSEP a_root[i]] : 0
        printf "{\"name\":%s,\"root\":%s,\"status\":%s,\"state\":%s,\"count\":%d,\"files\":%d,\"reason\":%s}",
          jstr(a_name[i]), jstr(a_root[i]), jstr(norm_status(a_state[i])),
          jstr(a_state[i]), c_val, a_files[i], jstr(a_detail[i])
      }
      printf "],\"findings\":["
      for (i = 1; i <= nf; i++) {
        if (i > 1) printf ","
        printf "{\"analyzer\":%s,\"shape\":%s,\"path\":%s,\"line\":%d,\"symbol\":%s,\"tier\":%d,\"excerpt\":%s}",
          jstr(f_analyzer[i]), jstr(f_shape[i]), jstr(f_path[i]),
          f_line[i], jstr(f_symbol[i]), f_tier[i], jstr(f_excerpt[i])
      }
      printf "],\"gaps\":["
      ng = 0
      for (i = 1; i <= na; i++) {
        if (a_state[i] == "skipped" || a_state[i] == "degraded" || (a_state[i] == "no-manifest" && a_files[i] > 0)) {
          ng++
          if (ng > 1) printf ","
          printf "{\"analyzer\":%s,\"root\":%s,\"state\":%s,\"reason\":%s}",
            jstr(a_name[i]), jstr(a_root[i]), jstr(a_state[i]), jstr(a_detail[i])
        }
      }
      printf "],\"uncovered\":["
      for (i = 1; i <= nu; i++) {
        if (i > 1) printf ","
        printf "{\"path\":%s,\"reason\":%s}", jstr(u_path[i]), jstr(u_reason[i])
      }
      printf "],\"notes\":["
      for (i = 1; i <= nn; i++) {
        if (i > 1) printf ","
        printf "%s", jstr(n_text[i])
      }
      printf "],\"summary\":{\"analyzers\":{\"ran\":%d,\"skipped\":%d,\"degraded\":%d,\"scanned_zero_files\":%d,\"no_manifest\":%d},\"coverage\":{\"covered\":%d,\"uncovered\":%d},\"candidates\":{\"total\":%d,\"emitted\":%d,\"dropped_by_cap\":%d,\"cap\":%d},\"total\":{\"files_with_findings\":%d,\"t1\":%d,\"t2\":%d,\"t3\":%d}}}\n",
        a_ran + 0, a_skip + 0, a_deg + 0, a_zero + 0, a_noman + 0,
        cov_n + 0, uncov_n + 0,
        cand_tot + 0, cand_emit + 0, cand_drop + 0, cand_cap + 0,
        tot_files + 0, tot_t1 + 0, tot_t2 + 0, tot_t3 + 0
    }
  ' "$analyzers_tsv" "$emitted_tsv" "$uncovered_tsv" "$notes_tsv"
}
