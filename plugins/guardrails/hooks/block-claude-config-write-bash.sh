# shellcheck shell=bash disable=SC2034,SC2004  # the BCCW_* globals are declared and read in block-claude-config-write.sh

bccw::split_opts() {
  local verb="$1" valopts="" w c rest
  shift
  local -a a=("$@")
  local -i i n=$# end=0 k
  BCCW_OPS=()
  BCCW_TDIR=""
  BCCW_REC=0
  BCCW_NOTDIR=0
  BCCW_INPLACE=0
  case "$verb" in
    cp | mv | ln) valopts=St ;;
    install) valopts=mogSt ;;
    rsync) valopts=efTB ;;
    scp) valopts=cFiloPS ;;
    sed | gsed) valopts=ef ;;
    perl) valopts=eEIMm ;;
    truncate) valopts=sro ;;
    xargs) valopts='I i n P L d E s a' ;;
    *) ;;
  esac
  for ((i = 0; i < n; i++)); do
    w="${a[i]}"
    if ((end)) || [[ "$w" == - || "$w" != -* ]]; then
      BCCW_OPS+=("$w")
      continue
    fi
    case "$w" in
      --) end=1 ;;
      --target-directory=*) BCCW_TDIR="${w#*=}" ;;
      --target-directory) BCCW_TDIR="${a[i + 1]-}" && i+=1 ;;
      --no-target-directory) BCCW_NOTDIR=1 ;;
      --recursive | --archive) BCCW_REC=1 ;;
      --in-place | --in-place=*) BCCW_INPLACE=1 ;;
      --suffix | --mode | --owner | --group | --rsh | --exclude | --include | --filter | --chmod | --exclude-from | \
        --include-from | --files-from | --link-dest | --compare-dest | --copy-dest | --backup-dir | --temp-dir | \
        --partial-dir | --log-file | --password-file | --rsync-path | --out-format | --chown | --expression | \
        --file | --size | --reference)
        i+=1
        ;;
      --*) ;;
      *)
        for ((k = 1; k < ${#w}; k++)); do
          c="${w:k:1}"
          rest="${w:k+1}"
          case "$c" in
            r | R | a) BCCW_REC=1 ;;
            T) [[ "$verb" == cp || "$verb" == mv || "$verb" == ln || "$verb" == install ]] && BCCW_NOTDIR=1 ;;
            i)
              BCCW_INPLACE=1
              [[ "$verb" == sed || "$verb" == gsed || "$verb" == perl ]] && break
              ;;
            *) ;;
          esac
          if [[ "$c" == t && "$valopts" == *t* ]]; then
            if [[ -n "$rest" ]]; then BCCW_TDIR="$rest"; else BCCW_TDIR="${a[i + 1]-}" && i+=1; fi
            break
          fi
          if [[ -n "$valopts" && "$valopts" == *"$c"* ]]; then
            [[ -n "$rest" ]] || i+=1
            break
          fi
        done
        ;;
    esac
  done
}

bccw::copy() {
  local verb="$1" dest="" s base
  shift
  bccw::split_opts "$verb" "$@"
  local -a ops=(${BCCW_OPS[@]+"${BCCW_OPS[@]}"}) srcs=()
  local -i n=${#ops[@]} rec=$BCCW_REC
  [[ "$verb" == rsync || "$verb" == mv || "$verb" == scp ]] && rec=1
  if [[ -n "$BCCW_TDIR" ]]; then
    dest="$BCCW_TDIR"
    srcs=(${ops[@]+"${ops[@]}"})
  elif ((n >= 2)); then
    dest="${ops[n - 1]}"
    srcs=("${ops[@]:0:n-1}")
  elif ((n == 1)) && [[ "$verb" == ln ]]; then
    dest=.
    srcs=("${ops[0]}")
  else
    return 0
  fi
  if [[ "$verb" == mv || "$verb" == ln ]]; then
    for s in ${srcs[@]+"${srcs[@]}"}; do bccw::check_target "$s" r; done
  fi
  if ((BCCW_NOTDIR)); then
    if ((rec)); then bccw::check_target "$dest" r; else bccw::check_target "$dest" w; fi
    return 0
  fi
  bccw::check_target "$dest" w
  for s in ${srcs[@]+"${srcs[@]}"}; do
    base="${s//\\//}"
    base="${base%/}"
    base="${base##*/}"
    if [[ "$base" == . || "$base" == *'*'* || "$s" == */ ]]; then
      ((rec)) && bccw::check_target "$dest" r
    elif ((rec)); then
      bccw::check_target "${dest%/}/$base" r
    else
      bccw::check_target "${dest%/}/$base" w
    fi
  done
}

bccw::each_op() {
  local kind="$1" verb="$2" w
  shift 2
  bccw::split_opts "$verb" "$@"
  [[ "$kind" == w && $BCCW_REC == 1 ]] && kind=r
  for w in ${BCCW_OPS[@]+"${BCCW_OPS[@]}"}; do bccw::check_target "$w" "$kind"; done
}

bccw::default_ops() {
  local w
  for w in "$@"; do
    case "$w" in
      -*=*) bccw::check_target "${w#*=}" w loose ;;
      -*) ;;
      *) bccw::check_target "$w" w loose ;;
    esac
  done
}

bccw::is_reader() {
  case "$1" in
    cat | tac | nl | less | more | head | tail | jq | yq | gojq | grep | egrep | fgrep | rg | ag | ack | ls | exa | eza | \
      lsd | tree | stat | file | wc | diff | cmp | comm | md5sum | sha1sum | sha224sum | sha256sum | sha384sum | \
      sha512sum | b2sum | cksum | sum | test | '[' | '[[' | ']]' | echo | printf | readlink | realpath | dirname | \
      basename | du | df | od | xxd | hexdump | strings | column | bat | batcat | source | . | which | type | whereis | \
      true | false | : | sleep | date | shellcheck | chezmoi | case | select | let | ')' | '}' | 'fi' | 'done' | 'esac' | \
      get-content | gc | get-childitem | gci | dir | get-item | gi | test-path | select-string | sls | \
      resolve-path | rvpa | split-path | join-path | get-filehash | write-output | write-host | out-host | \
      measure-object | convertfrom-json | convertto-json | get-acl | get-itemproperty | gp | format-list | fl | \
      format-table | ft | select-object | where-object | foreach-object | '%' | '?')
      return 0
      ;;
    *) return 1 ;;
  esac
}

bccw::downloader() {
  local verb="$1" w c
  shift
  local -a a=("$@")
  local -i i k
  for ((i = 0; i < ${#a[@]}; i++)); do
    w="${a[i]}"
    case "$w" in
      --output=* | --output-document=* | --output-file=*) bccw::check_target "${w#*=}" w ;;
      --output | --output-document | --output-file) bccw::check_target "${a[i + 1]-}" w && i+=1 ;;
      --*) ;;
      -?*)
        for ((k = 1; k < ${#w}; k++)); do
          c="${w:k:1}"
          if [[ ("$verb" == curl && "$c" == o) || ("$verb" == wget && ("$c" == O || "$c" == o)) ]]; then
            if ((k + 1 < ${#w})); then bccw::check_target "${w:k+1}" w; else bccw::check_target "${a[i + 1]-}" w && i+=1; fi
            break
          fi
        done
        ;;
      *) ;;
    esac
  done
}

bccw::find() {
  local w p v
  local -a paths=() a=("$@") exec=()
  local -i i n=$# del=0
  for ((i = 0; i < n; i++)); do
    w="${a[i]}"
    [[ "$w" == -* || "$w" == '(' || "$w" == '!' ]] && break
    paths+=("$w")
  done
  ((${#paths[@]})) || paths=(.)
  for (( ; i < n; i++)); do
    case "${a[i]}" in
      -delete) del=1 ;;
      -name | -iname | -path | -ipath | -wholename | -iwholename)
        BCCW_FIND_NAMES+=("${a[i + 1]-}")
        i+=1
        ;;
      -exec | -execdir | -ok | -okdir)
        exec=()
        for ((i++; i < n; i++)); do
          [[ "${a[i]}" == ';' || "${a[i]}" == '+' ]] && break
          exec+=("${a[i]}")
        done
        ((${#exec[@]})) || continue
        v="${exec[0]##*/}"
        v="${v,,}"
        v="${v%.exe}"
        case "$v" in
          cp | install | ln | rsync | scp) [[ "${exec[-1]}" == *'{}'* ]] && del=1 ;;
          *) bccw::is_reader "$v" || del=1 ;;
        esac
        for p in ${paths[@]+"${paths[@]}"}; do
          bccw::check_words "${exec[@]//\{\}/${p%/}/_}"
        done
        ;;
      *) ;;
    esac
  done
  if ((del)); then
    for p in ${paths[@]+"${paths[@]}"}; do bccw::find_root "$p"; done
  fi
  BCCW_FIND_NAMES=()
}

bccw::find_root() {
  local p e pat
  local -a all=()
  if ! bccw::resolve_to p "$1" || [[ "$p" == *[*?[]* ]]; then
    bccw::check_target "$1" r
    return 0
  fi
  if bccw::protected "$p"; then
    bccw::hit "$p"
    return 0
  fi
  p="${p,,}"
  [[ "$p" == / ]] && p=""
  bccw::entries_to all
  for e in "${all[@]}" ${BCCW_DATA[@]+"${BCCW_DATA[@]}"}; do
    [[ "$e" == "$p"/* ]] || continue
    if ((${#BCCW_FIND_NAMES[@]} == 0)) || bccw::is_tree "$e" || [[ " ${BCCW_DATA[*]-} " == *" $e "* ]]; then
      bccw::hit "$e"
      return 0
    fi
    for pat in "${BCCW_FIND_NAMES[@]}"; do
      pat="${pat,,}"
      # shellcheck disable=SC2053  # the find filter is a glob
      if [[ "${e##*/}" == $pat || "$e" == $pat || "$e" == *${pat#.} ]]; then
        bccw::hit "$e"
        return 0
      fi
    done
  done
}

bccw::tar() {
  local w
  local -a a=("$@")
  local -i i x=0
  for ((i = 0; i < ${#a[@]}; i++)); do
    w="${a[i]}"
    case "$w" in
      --extract | --get) x=1 ;;
      --*) ;;
      -*) [[ "$w" == *x* ]] && x=1 ;;
      *) ((i == 0)) && [[ "$w" == *x* ]] && x=1 ;;
    esac
  done
  ((x)) || return 0
  for ((i = 0; i < ${#a[@]}; i++)); do
    case "${a[i]}" in
      -C | --directory) bccw::check_target "${a[i + 1]-}" r ;;
      --directory=*) bccw::check_target "${a[i]#*=}" r ;;
      *) ;;
    esac
  done
}

bccw::git() {
  local w sub=""
  local -a a=("$@") dirs=() ops=()
  local -i i
  for ((i = 0; i < ${#a[@]}; i++)); do
    w="${a[i]}"
    if [[ -z "$sub" ]]; then
      case "$w" in
        -C) dirs+=("${a[i + 1]-}") && i+=1 ;;
        -c | --git-dir | --work-tree | --namespace | --config-env) i+=1 ;;
        --work-tree=* | --git-dir=*) dirs+=("${w#*=}") ;;
        -*) ;;
        *) sub="$w" ;;
      esac
    elif [[ "$w" != -* ]]; then
      ops+=("$w")
    fi
  done
  case "$sub" in
    checkout | switch | restore | reset | pull | merge | rebase | cherry-pick | revert | apply | am | clone | init | \
      worktree | stash | rm | mv | clean | checkout-index | read-tree | sparse-checkout | submodule) ;;
    *) return 0 ;;
  esac
  for w in ${dirs[@]+"${dirs[@]}"}; do bccw::check_target "$w" w; done
  for w in ${ops[@]+"${ops[@]}"}; do bccw::check_target "$w" w; done
}

bccw::claude_cli() {
  local args="${*,,}"
  if [[ " $args " =~ \ plugins?\ (marketplace\ )?(disable|uninstall|remove|rm)\  ||
    " $args " =~ \ config\ (set|add|remove|rm)\  ]]; then
    bccw::hit "a Claude Code plugin or config change"
  fi
}

bccw::interpreter() {
  local verb="$1" w
  shift
  local -a a=("$@")
  local -i i inline=0 script=0
  for ((i = 0; i < ${#a[@]}; i++)); do
    w="${a[i]}"
    if ((inline || script)); then
      bccw::check_target "$w" w loose
      continue
    fi
    case "$w" in
      -c | -e | -E | -r | -p | --eval | --print | eval)
        bccw::textcheck "${a[i + 1]-}" && bccw::hit "inline code"
        i+=1
        inline=1
        ;;
      -m) i+=1 && script=1 ;;
      -*) ;;
      *)
        if [[ "$verb" == awk || "$verb" == gawk || "$verb" == mawk ]]; then
          bccw::textcheck "$w" && bccw::hit "inline code"
          return 0
        fi
        script=1
        ;;
    esac
  done
}

bccw::shell_c() {
  local w
  local -i hasc=0 i
  local -a a=("$@")
  for ((i = 0; i < ${#a[@]}; i++)); do
    w="${a[i]}"
    case "$w" in
      -o | +o | -O | +O) i+=1 ;;
      --*) ;;
      -* | +*) [[ "$w" == *c* ]] && hasc=1 ;;
      *)
        ((hasc)) && BCCW_BQ+=("$w")
        return 0
        ;;
    esac
  done
}

bccw::pwsh_c() {
  local w
  local -i i
  local -a a=("$@")
  for ((i = 0; i < ${#a[@]}; i++)); do
    w="${a[i],,}"
    case "$w" in
      -c | -com* | /c | /command)
        BCCW_PQ+=("${a[*]:i+1}")
        return 0
        ;;
      -e | -ec | -en* | /encodedcommand)
        bccw::hit "an encoded PowerShell command"
        return 0
        ;;
      -file | -f | -fi*) return 0 ;;
      -executionpolicy | -ex* | -ep | -workingdirectory | -wd | -wo* | -windowstyle | -w | -wi* | -outputformat | \
        -of | -o | -ou* | -inputformat | -if | -inp* | -configurationname | -con* | -settingsfile | -se* | \
        -custompipename | -cu* | -psconsolefile | -ps* | -version | -v | -ve*)
        i+=1
        ;;
      -*) ;;
      *)
        BCCW_PQ+=("${a[*]:i}")
        return 0
        ;;
    esac
  done
}

bccw::record_assign() {
  [[ "$1" =~ ^([A-Za-z_][A-Za-z0-9_]*)=(.*)$ ]] || return 1
  local name="${BASH_REMATCH[1],,}" val="${BASH_REMATCH[2]}"
  [[ "$name" == cdpath ]] && BCCW_CDPATH=1
  # shellcheck disable=SC2016  # a literal $( the command assigned
  [[ "$val" == '$(mktemp'* ]] && val="${TMPDIR:-/tmp}/bccw-mktemp"
  BCCW_VARS[$name]="$val"
}

bccw::check_words() {
  [[ -z "$BCCW_HIT" ]] || return 0
  local -a w=("$@")
  local -i i=0 n=$#
  local v x
  while ((i < n)) && bccw::record_assign "${w[i]}"; do i+=1; done
  while ((i < n)); do
    v="${w[i]//\\//}"
    v="${v##*/}"
    v="${v,,}"
    v="${v%.exe}"
    case "$v" in
      sudo | doas)
        for ((i++; i < n; i++)); do
          case "${w[i]}" in
            -u | -g | -C | -D | -h | -p | -r | -t | -T | -U) i+=1 ;;
            -*) ;;
            *) break ;;
          esac
        done
        ;;
      env)
        for ((i++; i < n; i++)); do
          case "${w[i]}" in
            -u | -C | -S | --unset | --chdir | --split-string) i+=1 ;;
            -*) ;;
            *=*) bccw::record_assign "${w[i]}" ;;
            *) break ;;
          esac
        done
        ;;
      nice | ionice)
        for ((i++; i < n; i++)); do
          case "${w[i]}" in
            -n | -c | -p) i+=1 ;;
            -*) ;;
            *) break ;;
          esac
        done
        ;;
      timeout)
        for ((i++; i < n; i++)); do
          case "${w[i]}" in
            -s | -k | --signal | --kill-after) i+=1 ;;
            -*) ;;
            *)
              i+=1
              break
              ;;
          esac
        done
        ;;
      command | builtin | exec | nohup | time | stdbuf | chronic | unbuffer | caffeinate | busybox | toybox)
        for ((i++; i < n; i++)); do [[ "${w[i]}" == -* ]] || break; done
        ;;
      *) break ;;
    esac
  done
  ((i < n)) || return 0
  local -a rest=("${w[@]:i+1}")
  case "$v" in
    cd | chdir | set-location | sl)
      x=""
      for x in ${rest[@]+"${rest[@]}"}; do [[ "$x" == -[LPe] ]] || break; done
      [[ "$x" == -[LPe] ]] && x=""
      bccw::cd "$x"
      ;;
    pushd | push-location) bccw::pushd "${rest[0]-}" ;;
    popd | pop-location) bccw::popd ;;
    for)
      if ((${#rest[@]} >= 2)) && [[ "${rest[1]}" == in ]]; then
        x=""
        for v in "${rest[@]:2}"; do x+="$v"$'\n'; done
        BCCW_LOOP[${rest[0]}]="${x%$'\n'}"
      fi
      ;;
    export | declare | typeset | local | readonly)
      for x in ${rest[@]+"${rest[@]}"}; do bccw::record_assign "$x"; done
      ;;
    cp | mv | install | ln | rsync | scp) bccw::copy "$v" ${rest[@]+"${rest[@]}"} ;;
    tee | truncate | sponge | chmod | chown | chgrp | touch | mkdir) bccw::each_op w "$v" ${rest[@]+"${rest[@]}"} ;;
    rm | rmdir | unlink | shred) bccw::each_op r "$v" ${rest[@]+"${rest[@]}"} ;;
    sed | gsed)
      bccw::split_opts "$v" ${rest[@]+"${rest[@]}"}
      ((BCCW_INPLACE)) && bccw::each_op w "$v" ${rest[@]+"${rest[@]}"}
      for x in ${rest[@]+"${rest[@]}"}; do bccw::textcheck "$x" && [[ "$x" =~ (^|[;[:space:]])w ]] && bccw::hit "$x"; done
      ;;
    sort)
      for ((i = 0; i < ${#rest[@]}; i++)); do
        case "${rest[i]}" in
          -o | --output) bccw::check_target "${rest[i + 1]-}" w ;;
          --output=* | -o?*) x="${rest[i]#--output=}" && bccw::check_target "${x#-o}" w ;;
          *) ;;
        esac
      done
      ;;
    dd)
      for x in ${rest[@]+"${rest[@]}"}; do [[ "$x" == of=* ]] && bccw::check_target "${x#of=}" w; done
      ;;
    curl | wget) bccw::downloader "$v" ${rest[@]+"${rest[@]}"} ;;
    tar | bsdtar) bccw::tar ${rest[@]+"${rest[@]}"} ;;
    unzip)
      for ((i = 0; i < ${#rest[@]}; i++)); do
        [[ "${rest[i]}" == -d ]] && bccw::check_target "${rest[i + 1]-}" r
      done
      ;;
    find) bccw::find ${rest[@]+"${rest[@]}"} ;;
    xargs)
      bccw::split_opts xargs ${rest[@]+"${rest[@]}"}
      ((${#BCCW_OPS[@]})) && bccw::check_words "${BCCW_OPS[@]}"
      ;;
    git) bccw::git ${rest[@]+"${rest[@]}"} ;;
    claude) bccw::claude_cli ${rest[@]+"${rest[@]}"} ;;
    bash | sh | zsh | dash | ksh | mksh) bccw::shell_c ${rest[@]+"${rest[@]}"} ;;
    eval) BCCW_BQ+=("${rest[*]}") ;;
    pwsh | powershell) bccw::pwsh_c ${rest[@]+"${rest[@]}"} ;;
    python* | py | node | nodejs | deno | bun | ruby | perl | php | lua | awk | gawk | mawk | osascript | rscript)
      bccw::interpreter "$v" ${rest[@]+"${rest[@]}"}
      ((BCCW_SEG_HEREDOC)) && bccw::textcheck "$BCCW_COMMAND" && bccw::hit "an inline script"
      if [[ "$v" == perl ]]; then
        bccw::split_opts perl ${rest[@]+"${rest[@]}"}
        ((BCCW_INPLACE)) && bccw::each_op w perl ${rest[@]+"${rest[@]}"}
      fi
      ;;
    *)
      bccw::is_reader "$v" || bccw::default_ops ${rest[@]+"${rest[@]}"}
      ;;
  esac
  return 0
}

# shellcheck disable=SC2329  # invoked by hook::bash_parse_segments
bccw::segment() {
  [[ -z "$BCCW_HIT" ]] || return 0
  local i op tg
  BCCW_SEG_HEREDOC=0
  for ((i = 0; i < ${#HOOK_SEG_REDIR_OP[@]}; i++)); do
    op="${HOOK_SEG_REDIR_OP[i]}"
    tg="${HOOK_SEG_REDIR_TARGET[i]-}"
    [[ "${HOOK_SEG_REDIR_OPAQUE[i]-0}" == 1 ]] && continue
    case "$op" in
      '>' | '>>' | '>|' | '<>') bccw::check_target "$tg" w ;;
      '>&') [[ "$tg" =~ ^([0-9]+|-)$ ]] || bccw::check_target "$tg" w ;;
      '<<' | '<<-' | '<<<') BCCW_SEG_HEREDOC=1 ;;
      *) ;;
    esac
  done
  bccw::check_words "$@"
  return 0
}
