# shellcheck shell=bash

[[ -n "${_HOOK_UTILS_LOADED:-}" || -n "${_HOOK_GIT_PARSE_LOADED:-}" ]] && return 0
readonly _HOOK_GIT_PARSE_LOADED=1

if ! declare -F hook::env_s_split >/dev/null 2>&1; then
  # shellcheck source=hook-shell-words.sh
  source "${BASH_SOURCE[0]%/*}/hook-shell-words.sh"
fi

hook::git_is_bin() {
  local b="${1##*/}"
  b="${b##*\\}"
  local lc="${b,,}"
  # WSL runs a Windows git.exe from Linux too:
  # https://learn.microsoft.com/en-us/windows/wsl/filesystems#run-windows-tools-from-linux
  [[ "$lc" == git.exe || "$lc" == git.cmd ]] && return 0
  case "${OSTYPE:-}" in
    msys* | cygwin* | win32) [[ "$lc" == git ]] ;;
    *) [[ "$b" == git ]] ;;
  esac
}

hook::wrapper_chdir_record() {
  local -n slot="$1"
  local dir="$2"
  [[ -n "$dir" ]] || return 0
  if ((slot < 0)); then
    HOOK_GIT_RESOLVED_WRAPPER_DIRS+=("$dir")
    slot=$((${#HOOK_GIT_RESOLVED_WRAPPER_DIRS[@]} - 1))
  else
    HOOK_GIT_RESOLVED_WRAPPER_DIRS[slot]="$dir"
  fi
}

hook::launcher_scan() {
  local name="$1" short="" long="" operands=0 k=0 j t width exec_mode=0 IFS=$' \t\n'
  shift
  local -a a=("$@")
  local n=$#
  HOOK_LAUNCHER_SKIP=$n
  HOOK_LAUNCHER_TEXT=""
  HOOK_LAUNCHER_HAS_TEXT=0

  if [[ "$name" == runuser ]]; then
    for t in "$@"; do
      [[ "$t" == -- ]] && break
      [[ "$t" == -u* || "$t" == --user || "$t" == --user=* ]] && exec_mode=1
    done
  fi
  if [[ "$name" == su || "$name" == sg ]] || { [[ "$name" == runuser ]] && ((! exec_mode)); }; then
    for ((k = 0; k < n; k++)); do
      t="${a[k]}"
      if [[ "$t" == --command=* || "$t" == --session-command=* ]]; then
        HOOK_LAUNCHER_TEXT="${t#*=}"
      elif [[ "$t" == --command || "$t" == --session-command || "$t" =~ ^-[flmpPT]*c$ ]]; then
        ((k + 1 < n)) || return 0
        HOOK_LAUNCHER_TEXT="${a[k + 1]}"
      elif [[ "$t" =~ ^-[flmpPT]*c(.+)$ ]]; then
        HOOK_LAUNCHER_TEXT="${BASH_REMATCH[1]}"
      else
        continue
      fi
      HOOK_LAUNCHER_HAS_TEXT=1
      return 0
    done
    if [[ "$name" == sg ]]; then
      if [[ "${a[0]-}" == - || "${a[0]-}" == -l ]]; then
        k=1
      elif [[ "${a[0]-}" == -* ]]; then
        return 0
      else
        k=0
      fi
      ((k + 1 < n)) || return 0
      HOOK_LAUNCHER_TEXT="${a[k + 1]}"
      HOOK_LAUNCHER_HAS_TEXT=1
    fi
    return 0
  fi

  k=0
  case "$name" in
    stdbuf) short=ioe long=" --input --output --error " ;;
    doas) short=uC ;;
    ionice) short=cnpPu long=" --class --classdata --pid --pgid --uid " ;;
    taskset) operands=1 ;;
    chrt) short=TPDUX long=" --sched-runtime --sched-period --sched-deadline --clamp-min --clamp-max " operands=1 ;;
    chroot) long=" --userspec --groups " operands=1 ;;
    flock) short=wE long=" --wait --timeout --conflict-exit-code " operands=1 ;;
    unshare) short=RwSGl long=" --root --wd --setuid --setgid --load-interp --map-user --map-users --map-group --map-groups --propagation --setgroups --monotonic --boottime " ;;
    nsenter) short=tSG long=" --target --setuid --setgid " ;;
    setpriv) long=" --ambient-caps --in""h-caps --bounding-set --ruid --euid --rgid --egid --reuid --regid --groups --securebits --pdeathsig --selinux-label --apparmor-profile " ;;
    prlimit) short=po long=" --pid --output " ;;
    numactl) short=iwpPcNCmSfoLMI long=" --interleave --weighted-interleave --preferred --preferred-many --cpubind --cpunodebind --physcpubind --membind --shm --file --offset --length --shmmode --shmid " ;;
    systemd-run) short=HMCupE long=" --host --machine --capsule --unit --property --description --slice --service-type --uid --gid --nice --working-directory --setenv --on-active --on-boot --on-startup --on-unit-active --on-unit-inactive --on-calendar --timer-property --path-property --socket-property " ;;
    runuser) short=ugGsw long=" --user --group --supp-group --shell --whitelist-environment " ;;
    time) short=of long=" --format --output " ;;
    watch) short=nqs long=" --interval --equexit --shotsdir " ;;
    xargs) short=adEILnPs long=" --arg-file --delimiter --max-args --max-procs --max-chars " ;;
    caffeinate) short=tw ;;
    *) ;;
  esac
  while ((k < n)) && [[ "${a[k]}" == -* ]]; do
    t="${a[k]}"
    [[ "$name" == flock && ("$t" == -c || "$t" == --command) ]] && break
    ((k++))
    [[ "$t" == -- ]] && break
    width=0
    if [[ "$t" == --* ]]; then
      [[ "$t" == --exec ]] && exec_mode=1
      [[ "$long" == *" $t "* ]] && width=1
    else
      for ((j = 1; j < ${#t}; j++)); do
        [[ "${t:j:1}" == x ]] && exec_mode=1
        [[ -n "$short" && "$short" == *"${t:j:1}"* ]] || continue
        ((j == ${#t} - 1)) && width=1
        break
      done
    fi
    ((k += width))
  done
  if ((operands && k < n)) && [[ "$name" != chrt || "${a[k]}" =~ ^[0-9]+$ ]]; then ((k++)); fi
  if [[ "$name" == flock && ("${a[k]-}" == -c || "${a[k]-}" == --command) ]]; then
    ((k + 1 < n)) || return 0
    HOOK_LAUNCHER_TEXT="${a[k + 1]}"
    HOOK_LAUNCHER_HAS_TEXT=1
  elif [[ "$name" == watch ]] && ((! exec_mode && k < n)); then
    HOOK_LAUNCHER_TEXT="${a[*]:k}"
    HOOK_LAUNCHER_HAS_TEXT=1
  else
    HOOK_LAUNCHER_SKIP=$k
  fi
  return 0
}

# shellcheck disable=SC2034 # false-positive: hook::wrapper_chdir_record writes env_ci and sudo_ci by name, and guards read the rest
hook::git_resolve_index() {
  [[ -n "${HOOK_SHELL_VARS_FROZEN:-}" ]] || hook::shell_vars_note "$@"
  HOOK_GIT_RESOLVED_WORDS=("$@")
  HOOK_GIT_RESOLVED_GI=-1
  HOOK_GIT_RESOLVED_OPAQUE=0
  HOOK_GIT_RESOLVED_WRAPPER_DIRS=()
  HOOK_GIT_RESOLVED_STOP=-1
  HOOK_GIT_RESOLVED_TEXT=""
  HOOK_GIT_RESOLVED_TEXT_KIND=""
  # shellcheck disable=SC2178 # false-positive: a nameref to an array, not a string
  local -n w=HOOK_GIT_RESOLVED_WORDS
  local n=${#w[@]} i=0 tok fb=-1 spliced=0

  while ((i < n)); do
    tok="${w[i]}"
    if [[ "$tok" == *=* ]]; then
      [[ "$tok" =~ ^[A-Za-z_][A-Za-z0-9_]*(\[[^]]*\])?\+?= || "$tok" != *[\$\`]* ]] ||
        ((fb >= 0)) || fb=$i
      ((i++))
      continue
    fi

    case "${tok##*/}" in
      env)
        ((i++))
        local env_past_optmark=0 env_ci=-1 etok
        while ((i < n)); do
          if ((env_past_optmark == 0)) && [[ "${w[i]}" == -* ]]; then
            etok="${w[i]}"
            while [[ "$etok" =~ ^-[i0v](.+)$ ]]; do etok="-${BASH_REMATCH[1]}"; done
            case "$etok" in
              --)
                ((i++))
                env_past_optmark=1
                ;;
              -S* | --split-string | --split-string=*)
                local sval skip=1
                if [[ "$etok" == -S || "$etok" == --split-string ]]; then
                  sval="${w[i + 1]-}"
                  skip=2
                else
                  sval="${etok#-S}"
                  sval="${sval#--split-string=}"
                fi
                hook::env_s_split "$sval"
                w=(${HOOK_ENV_S_WORDS[@]+"${HOOK_ENV_S_WORDS[@]}"} "${w[@]:i+skip}")
                n=${#w[@]}
                i=0
                fb=-1
                continue
                ;;
              -C | --chdir)
                ((i + 1 < n)) && hook::wrapper_chdir_record env_ci "${w[i + 1]}"
                ((i += 2))
                ;;
              --chdir=*)
                hook::wrapper_chdir_record env_ci "${etok#--chdir=}"
                ((i++))
                ;;
              -C*)
                hook::wrapper_chdir_record env_ci "${etok#-C}"
                ((i++))
                ;;
              -u | --unset) ((i += 2)) ;;
              *) ((i++)) ;;
            esac
          elif [[ "${w[i]}" == *=* ]]; then
            env_past_optmark=1
            ((i++))
          else
            break
          fi
        done
        continue
        ;;
      nice | nohup)
        ((i++))
        while ((i < n)) && [[ "${w[i]}" == -* ]]; do
          case "${w[i]}" in
            -n | --adjustment) ((i += 2)) ;;
            *) ((i++)) ;;
          esac
        done
        ((i < n)) && [[ "${w[i]}" =~ ^-?[0-9]+$ ]] && ((i++))
        continue
        ;;
      sudo)
        ((i++))
        local sudo_ci=-1 stok sudo_re="^-[${_HOOK_SUDO_BOOL_FLAGS}](.+)$"
        while ((i < n)) && [[ "${w[i]}" == -* ]]; do
          stok="${w[i]}"
          while [[ "$stok" =~ $sudo_re ]]; do stok="-${BASH_REMATCH[1]}"; done
          case "$stok" in
            --)
              ((i++))
              break
              ;;
            -D | --chdir)
              ((i + 1 < n)) && hook::wrapper_chdir_record sudo_ci "${w[i + 1]}"
              ((i += 2))
              ;;
            --chdir=*)
              hook::wrapper_chdir_record sudo_ci "${stok#--chdir=}"
              ((i++))
              ;;
            -D*)
              hook::wrapper_chdir_record sudo_ci "${stok#-D}"
              ((i++))
              ;;
            *) if hook::sudo_opt_takes_value "$stok"; then ((i += 2)); else ((i++)); fi ;;
          esac
        done
        continue
        ;;
      timeout)
        ((i++))
        while ((i < n)) && [[ "${w[i]}" == -* ]]; do
          case "${w[i]}" in
            -s | --signal | -k | --kill-after) ((i += 2)) ;;
            *) ((i++)) ;;
          esac
        done
        ((i < n)) && [[ "${w[i]}" =~ ^[0-9]+([.][0-9]+)?(s|m|h|d)?$ ]] && ((i++))
        continue
        ;;
      xargs | gxargs)
        ((i++))
        while ((i < n)) && [[ "${w[i]}" == -* ]]; do
          case "${w[i]}" in
            --)
              ((i++))
              break
              ;;
            --arg-file | --delimiter | --max-args | --max-procs | --max-chars | --process-slot-var) ((i += 2)) ;;
            --*) ((i++)) ;;
            -*)
              local _xa="${w[i]:1}" _xk _xc _xtake=0
              for ((_xk = 0; _xk < ${#_xa}; _xk++)); do
                _xc="${_xa:_xk:1}"
                case "$_xc" in
                  a | d | E | I | L | n | P | s | J | R | S)
                    ((_xk == ${#_xa} - 1)) && _xtake=1
                    break
                    ;;
                  i | e | l) break ;;
                  *) ;;
                esac
              done
              ((i += 1 + _xtake))
              ;;
            *) ((i++)) ;;
          esac
        done
        continue
        ;;
      command | exec | builtin | eval | !)
        ((i++))
        while ((i < n)) && [[ "${w[i]}" == -* && "${w[i]}" != "--" ]]; do
          if [[ "${tok##*/}" == command && "${w[i]}" == -*[vV]* ]]; then
            break 2
          fi
          [[ "${w[i]}" == "-a" ]] && ((i++))
          ((i++))
        done
        ((i < n)) && [[ "${w[i]}" == "--" ]] && ((i++))
        if [[ "${tok##*/}" == eval && -z "$HOOK_GIT_RESOLVED_TEXT_KIND" ]]; then
          HOOK_GIT_RESOLVED_TEXT_KIND="eval"
          printf -v HOOK_GIT_RESOLVED_TEXT '%s ' "${w[@]:i}"
        fi
        continue
        ;;
      stdbuf | setsid | doas | ionice | taskset | chrt | chroot | flock | unshare | nsenter | setpriv | \
        prlimit | numactl | systemd-run | su | sg | runuser | time | watch | busybox | caffeinate)
        hook::launcher_scan "${tok##*/}" "${w[@]:i+1}"
        if ((HOOK_LAUNCHER_HAS_TEXT)); then
          HOOK_GIT_RESOLVED_TEXT_KIND=shell
          HOOK_GIT_RESOLVED_TEXT=$HOOK_LAUNCHER_TEXT
          break
        fi
        ((i += 1 + HOOK_LAUNCHER_SKIP))
        continue
        ;;
      repeat)
        ((i += 2))
        continue
        ;;
      if | then | elif | else | while | until | for | do | case | select | coproc | noglob | nocorrect | - | '{' | '}')
        ((i++))
        continue
        ;;
      *)
        if hook::git_is_bin "$tok"; then
          HOOK_GIT_RESOLVED_GI=$i
          return 0
        fi
        if [[ "$tok" != *[\$\`\(]* || "${tok##*[/\\]}" =~ ^[A-Za-z0-9._+-]+$ ]]; then
          HOOK_GIT_RESOLVED_STOP=$i
          break
        fi
        if ((! spliced)) && [[ -n "$HOOK_SHELL_VARS_ON" && -z "${HOOK_SHELL_VARS_FROZEN:-}${HOOK_SHELL_VARS[IFS]+x}" &&
          "$tok" =~ ^\$(\{([A-Za-z_][A-Za-z0-9_]*)\}|([A-Za-z_][A-Za-z0-9_]*))$ ]]; then
          local var="${BASH_REMATCH[2]}${BASH_REMATCH[3]}"
          case "$var" in
            _ | REPLY | MAPFILE | OPTARG | OPTIND | PWD | OLDPWD | COPROC | BASH*) var="" ;;
            *) ;;
          esac
          if [[ -n "$var" && -n "${HOOK_SHELL_VARS[$var]+x}" && "${HOOK_SHELL_VARS[$var]}" != '$' ]]; then
            local -a split=() _gri_saved=("${w[@]}") _gri_saved_dirs=(${HOOK_GIT_RESOLVED_WRAPPER_DIRS[@]+"${HOOK_GIT_RESOLVED_WRAPPER_DIRS[@]}"})
            local opaque_sub=-1 _gri_text="$HOOK_GIT_RESOLVED_TEXT" _gri_text_kind="$HOOK_GIT_RESOLVED_TEXT_KIND"
            spliced=1
            read -r -d '' -a split <<<"${HOOK_SHELL_VARS[$var]}"
            HOOK_SHELL_VARS_FROZEN=1 hook::git_resolve_index "${_gri_saved[@]}" &&
              hook::git_resolve_subcommand "$HOOK_GIT_RESOLVED_GI" "${HOOK_GIT_RESOLVED_WORDS[@]}" &&
              ((HOOK_GIT_SUB_IDX > i)) && opaque_sub=$((HOOK_GIT_SUB_IDX - 1 + ${#split[@]}))
            if HOOK_SHELL_VARS_FROZEN=1 hook::git_resolve_index "${_gri_saved[@]:0:i}" ${split[@]+"${split[@]}"} "${_gri_saved[@]:i+1}" &&
              { ((opaque_sub < 0)) ||
                { hook::git_resolve_subcommand "$HOOK_GIT_RESOLVED_GI" "${HOOK_GIT_RESOLVED_WORDS[@]}" &&
                  ((HOOK_GIT_SUB_IDX == opaque_sub)); }; }; then
              return 0
            fi
            w=("${_gri_saved[@]}")
            n=${#w[@]}
            HOOK_GIT_RESOLVED_WRAPPER_DIRS=(${_gri_saved_dirs[@]+"${_gri_saved_dirs[@]}"})
            HOOK_GIT_RESOLVED_GI=-1
            HOOK_GIT_RESOLVED_OPAQUE=0
            HOOK_GIT_RESOLVED_STOP=-1
            HOOK_GIT_RESOLVED_TEXT=$_gri_text
            HOOK_GIT_RESOLVED_TEXT_KIND=$_gri_text_kind
          fi
        fi
        ((fb >= 0)) || fb=$i
        ((i++))
        ;;
    esac
  done
  ((fb >= 0)) || return 1
  HOOK_GIT_RESOLVED_GI=$fb
  HOOK_GIT_RESOLVED_OPAQUE=1
}

hook::git_resolve_subcommand() {
  local gi="$1"
  shift
  local -a w=("$@")
  local nseg=${#w[@]} j gw kind
  HOOK_GIT_SUB=""
  HOOK_GIT_SUB_IDX=-1
  HOOK_GIT_CONFIG_VALUES=()
  HOOK_GIT_CONFIG_VALUE_KINDS=()

  j=$((gi + 1))
  while ((j < nseg)); do
    gw="${w[j]}"
    case "$gw" in
      -c | --config | --config-env | --config=* | --config-env=*)
        kind="inline"
        [[ "$gw" == --config-env* ]] && kind="env"
        if [[ "$gw" == *=* ]]; then
          HOOK_GIT_CONFIG_VALUES+=("${gw#*=}")
        elif ((++j < nseg)); then
          HOOK_GIT_CONFIG_VALUES+=("${w[j]}")
        else
          break
        fi
        HOOK_GIT_CONFIG_VALUE_KINDS+=("$kind")
        ((j++))
        ;;
      -C | --git-dir | --work-tree | --namespace | --super-prefix | --attr-source | --exec-path)
        ((j += 2))
        ;;
      -*)
        ((j++))
        ;;
      *)
        HOOK_GIT_SUB="$gw"
        HOOK_GIT_SUB_IDX=$j
        return 0
        ;;
    esac
  done
  return 1
}

hook::git_alias_expansion() {
  local sub="$1" i cv key kind
  local plain_exp="" plain_kind="" cmd_exp="" cmd_kind=""
  HOOK_GIT_ALIAS_EXPS=()
  # git config variable names are case-insensitive, so the key match folds case:
  # https://git-scm.com/docs/git-config#_syntax
  for i in "${!HOOK_GIT_CONFIG_VALUES[@]}"; do
    cv="${HOOK_GIT_CONFIG_VALUES[i]}"
    key="${cv%%=*}"
    kind="${HOOK_GIT_CONFIG_VALUE_KINDS[i]:-inline}"
    if [[ "${key,,}" == "alias.${sub,,}" ]]; then
      plain_exp="${cv#*=}"
      plain_kind="$kind"
    elif [[ "${key,,}" == "alias.${sub,,}.command" ]]; then
      cmd_exp="${cv#*=}"
      cmd_kind="$kind"
    fi
  done
  [[ "$plain_kind" == "env" || "$cmd_kind" == "env" ]] && return 2
  [[ -n "$plain_kind" ]] && HOOK_GIT_ALIAS_EXPS+=("$plain_exp")
  [[ -n "$cmd_kind" ]] && HOOK_GIT_ALIAS_EXPS+=("$cmd_exp")
  ((${#HOOK_GIT_ALIAS_EXPS[@]})) && return 0
  return 1
}

hook::git_program_is_another() {
  local v
  [[ -z "${HOOK_BPS_SPAN:-}" && -z "${__hu_bspan:-}" ]] || return 1
  if [[ -n "${__hu_bcmd:-}" && "$__hu_bcmd" != "${COMMAND-}" ]]; then
    [[ -n "${HOOK_BPS_ZSH_AS:-}" && "${COMMAND-}" == "${HOOK_BPS_ZSH_FOR:-}" && "$__hu_bcmd" == "$HOOK_BPS_ZSH_AS" ]] || return 1
  fi
  declare -F hook::bash_binding >/dev/null && hook::bash_binding "$1" "${COMMAND-}" || return 1
  # shellcheck disable=SC2154 # false-positive: set by hook::bash_binding
  ((${#HOOK_BIND_VALUES[@]} > 0)) || return 1
  for v in "${HOOK_BIND_VALUES[@]}"; do
    if [[ ! "$v" =~ ^[A-Za-z0-9._/+-]+$ ]] || hook::git_is_bin "$v"; then return 1; fi
  done
}

# shellcheck disable=SC2034 # false-positive: read by the guard that sources this file
hook::git_invocation() {
  HOOK_GITINV_GI=-1
  HOOK_GITINV_WORDS=()
  HOOK_GITINV_WRAPPER_DIRS=()
  HOOK_GITINV_SUB=""
  HOOK_GITINV_SUB_IDX=-1
  HOOK_GITINV_CONFIG_VALUES=()
  HOOK_GITINV_CONFIG_KINDS=()
  HOOK_GITINV_ALIAS_EXPS=()
  HOOK_GITINV_ALIAS_TERM="none"
  HOOK_GITINV_OPAQUE=0

  hook::git_resolve_index "$@" || return 1
  HOOK_GITINV_GI=$HOOK_GIT_RESOLVED_GI
  HOOK_GITINV_OPAQUE=$HOOK_GIT_RESOLVED_OPAQUE
  HOOK_GITINV_WORDS=(${HOOK_GIT_RESOLVED_WORDS[@]+"${HOOK_GIT_RESOLVED_WORDS[@]}"})
  HOOK_GITINV_WRAPPER_DIRS=(${HOOK_GIT_RESOLVED_WRAPPER_DIRS[@]+"${HOOK_GIT_RESOLVED_WRAPPER_DIRS[@]}"})

  hook::git_resolve_subcommand "$HOOK_GITINV_GI" "${HOOK_GITINV_WORDS[@]}" || return 2
  HOOK_GITINV_SUB="$HOOK_GIT_SUB"
  HOOK_GITINV_SUB_IDX=$HOOK_GIT_SUB_IDX
  HOOK_GITINV_CONFIG_VALUES=(${HOOK_GIT_CONFIG_VALUES[@]+"${HOOK_GIT_CONFIG_VALUES[@]}"})
  HOOK_GITINV_CONFIG_KINDS=(${HOOK_GIT_CONFIG_VALUE_KINDS[@]+"${HOOK_GIT_CONFIG_VALUE_KINDS[@]}"})

  if ((HOOK_GITINV_OPAQUE && ${#HOOK_GITINV_CONFIG_VALUES[@]})) && ! hook::git_subcommand_ignores_alias "$HOOK_GITINV_SUB" &&
    hook::git_program_is_another "${HOOK_GITINV_WORDS[HOOK_GITINV_GI]}"; then
    return 1
  fi

  hook::git_alias_expansion "$HOOK_GITINV_SUB"
  case $? in
    0)
      HOOK_GITINV_ALIAS_TERM="inline"
      HOOK_GITINV_ALIAS_EXPS=(${HOOK_GIT_ALIAS_EXPS[@]+"${HOOK_GIT_ALIAS_EXPS[@]}"})
      ;;
    2) HOOK_GITINV_ALIAS_TERM="config-env" ;;
    *) ;;
  esac
  ((HOOK_GITINV_OPAQUE)) && return 3
  return 0
}

# git ignores an alias that hides an existing command, except a deprecated one:
# https://git-scm.com/docs/git-config#Documentation/git-config.txt-alias
hook::git_subcommand_ignores_alias() {
  case "$1" in
    add | am | annotate | apply | archive | bisect | blame | branch | bundle | \
      cat-file | check-attr | check-ignore | check-mailmap | check-ref-format | checkout | \
      checkout-index | cherry | cherry-pick | clean | clone | column | commit | commit-graph | \
      commit-tree | config | describe | diff | diff-files | diff-index | diff-tree | \
      difftool | fetch | for-each-ref | format-patch | fsck | gc | grep | hash-object | help | \
      init | interpret-trailers | log | ls-files | ls-remote | ls-tree | merge | \
      merge-base | mv | notes | pull | push | range-diff | rebase | reflog | remote | repack | \
      replace | reset | restore | rev-list | rev-parse | revert | rm | shortlog | show | \
      show-ref | sparse-checkout | stash | status | switch | symbolic-ref | tag | \
      update-ref | version | worktree)
      return 0
      ;;
    *) return 1 ;;
  esac
}

hook::git_effective_dir_to() {
  local -n _ed_out="$1"
  shift
  local base="${HOOK_EFFECTIVE_BASE:-${HOOK_CWD:-${CLAUDE_PROJECT_DIR:-.}}}" i n=$# arg
  local -a a=("$@")
  for ((i = 0; i + 1 < n; i++)); do
    [[ "${a[i]}" == "-C" ]] || continue
    arg="${a[++i]}"
    [[ "$arg" == /* || "$arg" =~ ^[A-Za-z]:[\/] ]] || arg="$base/$arg"
    base="$arg"
  done
  _ed_out="$base"
}

hook::git_alias_reparse_to() {
  local -n _gar_out="$1"
  local body="${2#!}" a q
  shift 2
  for a in "$@"; do
    printf -v q '%q' "$a"
    body+=" $q"
  done
  _gar_out="$body"
}

# shellcheck disable=SC2154 # false-positive: HOOK_ALIAS_SEEN and HOOK_SHELL_ALIAS_SEEN are the caller's, read with a default
hook::git_alias_admit() {
  local kind="$1" key q w
  shift
  if [[ -z "${HOOK_ALIAS_ADMIT_ARMED:-}" ]]; then
    declare -gA HOOK_ALIAS_MEMO=()
    HOOK_ALIAS_WORK=0
    HOOK_ALIAS_ADMIT_ARMED=1
  fi
  local -a _gaa_seen=(${HOOK_ALIAS_SEEN[@]+"${HOOK_ALIAS_SEEN[@]}"})
  local -a _gaa_shell_seen=(${HOOK_SHELL_ALIAS_SEEN[@]+"${HOOK_SHELL_ALIAS_SEEN[@]}"})
  printf -v q '%q' "${HOOK_EFFECTIVE_BASE-}"
  key="$kind"$'\n'"$q"$'\n'"${#_gaa_seen[@]}"$'\n'"${#_gaa_shell_seen[@]}"$'\n'
  for w in ${_gaa_seen[@]+"${_gaa_seen[@]}"} ${_gaa_shell_seen[@]+"${_gaa_shell_seen[@]}"} "$@"; do
    printf -v q '%q' "$w"
    key+="$q"$'\n'
  done
  [[ -n "${HOOK_ALIAS_MEMO[$key]+x}" ]] && return 1
  HOOK_ALIAS_MEMO["$key"]=1
  ((++HOOK_ALIAS_WORK <= ${HOOK_ALIAS_WORK_MAX:-128})) && return 0
  return 2
}

hook::reset_analysis_state() {
  unset HOOK_ALIAS_ADMIT_ARMED HOOK_ALIAS_MEMO HOOK_ALIAS_WORK
  unset HOOK_ALIAS_SEEN HOOK_SHELL_ALIAS_SEEN HOOK_EFFECTIVE_BASE
  HOOK_SHELL_VARS=()
  HOOK_SHELL_VARS_STALE=""
}
