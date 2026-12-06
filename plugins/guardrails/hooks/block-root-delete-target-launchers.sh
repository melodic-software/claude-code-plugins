# shellcheck shell=bash

[[ -n "${_RDT_MOD_LAUNCHERS_LOADED:-}" ]] && return 0
_RDT_MOD_LAUNCHERS_LOADED=1

_RDT_DIR="${BASH_SOURCE[0]%/*}"
[[ "$_RDT_DIR" == "${BASH_SOURCE[0]}" ]] && _RDT_DIR=.
# shellcheck source=block-root-delete-target-state.sh
[[ -n "${_RDT_STATE_LOADED:-}" ]] || source "$_RDT_DIR/block-root-delete-target-state.sh" || exit 70

rdt_runuser_argv() {
  local off="$1"
  shift
  local -a a=("$@")
  local n=$# k=0 m w name hit hits opt ch val bad
  RDT_RU_CMDS=()
  RDT_RU_ARGV=()
  RDT_RU_QUOTED=()
  RDT_RU_U=0
  RDT_RU_SHELL=""
  while ((k < n)); do
    w="${a[k]}"
    case "$w" in
      --)
        for ((m = k + 1; m < n; m++)); do
          RDT_RU_ARGV+=("${a[m]}")
          RDT_RU_QUOTED+=("${HOOK_SEG_WORD_QUOTED[off + m]:-0}")
        done
        return 0
        ;;
      --?*)
        name="${w#--}"
        name="${name%%=*}"
        hit=""
        hits=0
        for opt in command session-command fast login preserve-environment pty no-pty shell group supp-group user whitelist-environment help version; do
          if [[ "$opt" == "$name" ]]; then
            hit="$opt"
            hits=1
            break
          fi
          if [[ -n "$name" && "$opt" == "$name"* ]]; then
            hit="$opt"
            hits=$((hits + 1))
          fi
        done
        ((hits == 1)) || hit=""
        if [[ -z "$hit" ]]; then
          if ((${#RDT_RU_ARGV[@]} == 0)); then
            k=$((k + 1))
            continue
          fi
          RDT_RU_ARGV+=("$w")
          RDT_RU_QUOTED+=("${HOOK_SEG_WORD_QUOTED[off + k]:-0}")
          k=$((k + 1))
          continue
        fi
        k=$((k + 1))
        case "$hit" in
          command | session-command | shell | group | supp-group | user | whitelist-environment)
            if [[ "$w" == *=* ]]; then
              val="${w#*=}"
            else
              val="${a[k]-}"
              ((k < n)) && k=$((k + 1))
            fi
            if [[ "$hit" == "command" || "$hit" == "session-command" ]]; then
              RDT_RU_CMDS+=("$val")
              [[ "$val" == "--" ]] && ((k < n)) && RDT_RU_CMDS+=("${a[k]}")
            fi
            [[ "$hit" == "user" ]] && RDT_RU_U=1
            [[ "$hit" == "shell" ]] && RDT_RU_SHELL="$val"
            ;;
          *) ;;
        esac
        continue
        ;;
      -?*)
        bad=0
        for ((m = 1; m < ${#w}; m++)); do
          ch="${w:m:1}"
          case "$ch" in
            f | l | m | p | P | T | h | V) ;;
            c | g | G | s | u | w) break ;;
            *)
              bad=1
              break
              ;;
          esac
        done
        if ((bad == 0)); then
          k=$((k + 1))
          if ((m < ${#w})); then
            val="${w:m+1}"
            if [[ -z "$val" ]]; then
              val="${a[k]-}"
              ((k < n)) && k=$((k + 1))
            fi
            [[ "$ch" == "c" ]] && RDT_RU_CMDS+=("$val")
            [[ "$ch" == "c" && "$val" == "--" ]] && ((k < n)) && RDT_RU_CMDS+=("${a[k]}")
            [[ "$ch" == "u" ]] && RDT_RU_U=1
            [[ "$ch" == "s" ]] && RDT_RU_SHELL="$val"
          fi
          continue
        fi
        if ((${#RDT_RU_ARGV[@]} == 0)); then
          k=$((k + 1))
          continue
        fi
        ;;
      *) ;;
    esac
    if ((RDT_RU_POSIX)); then
      for ((m = k; m < n; m++)); do
        RDT_RU_ARGV+=("${a[m]}")
        RDT_RU_QUOTED+=("${HOOK_SEG_WORD_QUOTED[off + m]:-0}")
      done
      return 0
    fi
    RDT_RU_ARGV+=("$w")
    RDT_RU_QUOTED+=("${HOOK_SEG_WORD_QUOTED[off + k]:-0}")
    k=$((k + 1))
  done
  return 0
}

rdt_ru_key_to() {
  local -n _rk_out="$1"
  printf -v _rk_out '%q ' "$RDT_RU_U" "$RDT_RU_SHELL" "${#RDT_RU_CMDS[@]}" ${RDT_RU_CMDS[@]+"${RDT_RU_CMDS[@]}"} \
    "${#RDT_RU_ARGV[@]}" ${RDT_RU_ARGV[@]+"${RDT_RU_ARGV[@]}"} ${RDT_RU_QUOTED[@]+"${RDT_RU_QUOTED[@]}"}
}

rdt_su_shell_run() {
  local prog="$RDT_RU_SHELL" name
  [[ -n "$prog" ]] || return 0
  name="${prog##*/}"
  name="${name,,}"
  name="${name%.exe}"
  case "$name" in
    bash | sh | zsh | dash | ksh | mksh) return 0 ;;
    *) ;;
  esac
  local -a av=(${RDT_RU_ARGV[@]+"${RDT_RU_ARGV[@]}"}) avq=(${RDT_RU_QUOTED[@]+"${RDT_RU_QUOTED[@]}"})
  HOOK_SEG_WORD_QUOTED=(0 ${avq[@]+"${avq[@]:1}"})
  rdt_check_segment "$prog" ${av[@]+"${av[@]:1}"}
}

# shellcheck disable=SC2034  # RDT_SC_NEXT is read by rdt_check_segment in bash-segment.sh
rdt_short_cluster_arg() {
  local w="$2" ops opt="" k ch
  RDT_SC_NEXT=0
  case "$1" in
    sudo)
      ops="aCcDgpRrTtUu"
      opt="h"
      ;;
    env) ops="aCu" ;;
    prlimit)
      ops="po"
      opt="cdefilmnqrstuvxy"
      ;;
    systemd-run) ops="HMCupE" ;;
    chrt) ops="DPTUX" ;;
    flock) ops="wE" ;;
    unshare) ops="RwSGl" ;;
    nsenter)
      ops="tNSG"
      opt="muinpCUTrwW"
      ;;
    numactl) ops="iwpPcNCmSfoLMI" ;;
    *) return 1 ;;
  esac
  for ((k = 1; k < ${#w}; k++)); do
    ch="${w:k:1}"
    if [[ "$ops" == *"$ch"* ]]; then
      ((k == ${#w} - 1)) && RDT_SC_NEXT=1
      return 0
    fi
    [[ -n "$opt" && "$opt" == *"$ch"* ]] && return 1
  done
  return 1
}

rdt_long_takes_arg() {
  local name="$2" ops fls o nop=0
  [[ -n "$name" ]] || return 1
  case "$1" in
    sudo)
      ops="other-user auth-type close-from login-class chdir group host prompt chroot role command-timeout type user"
      fls="background preserve-env edit set-home login remove-timestamp list preserve-groups shell validate askpass bell help reset-timestamp no-update non-interactive stdin version"
      ;;
    env)
      ops="unset chdir argv0 env0-from quoting-style"
      fls="ignore-environment null block-signal default-signal ignore-signal list-signal-handling debug help version"
      ;;
    setpriv)
      ops="in""h-caps ambient-caps ruid euid rgid egid reuid regid groups bounding-set securebits pdeathsig ptracer selinux-label apparmor-profile landlock-access landlock-rule list-landlock-rights seccomp-filter" # spellchecker:disable-line
      fls="dump nnp no-new-privs list-caps clear-groups keep-groups init-groups landlock-support list-landlock-access help reset-env version"
      ;;
    prlimit)
      ops="pid output"
      fls="as core cpu data fsize locks memlock msgqueue nice nofile nproc rss rtprio rttime sigpending stack version help noheadings raw verbose"
      ;;
    systemd-run)
      ops="host machine capsule unit property description slice expand-environment service-type uid gid nice working-directory root-directory setenv output json job-mode background path-property socket-property timer-property on-active on-boot on-startup on-unit-active on-unit-inactive on-calendar"
      fls="help version no-ask-password user system scope slice-inherit no-block remain-after-exit wait send-sighup same-dir same-root-dir tty pty pty-late pipe quiet verbose collect shell ignore-failure no-pager on-timezone-change on-clock-change"
      ;;
    timeout)
      ops="signal kill-after"
      fls="foreground preserve-status verbose help version"
      ;;
    nice)
      ops="adjustment"
      fls="help version"
      ;;
    ionice)
      ops="class classdata pid pgid uid"
      fls="ignore help version"
      ;;
    stdbuf)
      ops="input output error"
      fls="help version"
      ;;
    time)
      ops="format output"
      fls="append verbose portability quiet help version"
      ;;
    chrt)
      ops="sched-runtime sched-period sched-deadline clamp-min clamp-max"
      fls="all-tasks batch deadline deadline-overrun ext fifo idle pid help max other rr reset-on-fork reclaim-grub verbose version"
      ;;
    flock)
      ops="timeout wait conflict-exit-code start length fd"
      fls="shared exclusive unlock nonblocking nb close no-fork verbose fcntl help version"
      ;;
    unshare)
      ops="map-user map-users map-group map-groups owner propagation setgroups setuid setgid root wd monotonic boottime load-interp whitelist-env"
      fls="help version mount uts ipc net pid user cgroup time fork kill-child forward-signals mount-proc mount-binfmt map-root-user map-current-user map-auto map-subids keep-caps clear-env"
      ;;
    nsenter)
      ops="target net-socket setuid setgid"
      fls="all help version mount uts ipc net pid user cgroup time root wd wdns env no-fork join-cgroup preserve-credentials keep-caps user-parent follow-context"
      ;;
    numactl)
      ops="interleave weighted-interleave preferred preferred-many cpubind cpunodebind physcpubind membind shm file offset length shmmode shmid"
      fls="all show localalloc balancing hardware strict dump dump-nodes huge touch cpu-compress verify version"
      ;;
    chroot)
      ops="userspec groups"
      fls="skip-chdir help version"
      ;;
    *) return 1 ;;
  esac
  for o in $ops; do
    [[ "$o" == "$name" ]] && return 0
    [[ "$o" == "$name"* ]] && nop=$((nop + 1))
  done
  for o in $fls; do
    [[ "$o" == "$name" ]] && return 1
  done
  ((nop > 0))
}

# shellcheck disable=SC2034  # rdt_abbr is read by rdt_check_segment in bash-segment.sh
rdt_resolved_walk() {
  rdt_resolved=$((rdt_resolved + 1))
  ((rdt_resolved > MAX_RESOLVED_WALKS)) && rdt_block "too-many-abbreviations"
  local rdt_abbr=1
  local -a saved_q=(${HOOK_SEG_WORD_QUOTED[@]+"${HOOK_SEG_WORD_QUOTED[@]}"})
  rdt_check_segment "$@"
  HOOK_SEG_WORD_QUOTED=(${saved_q[@]+"${saved_q[@]}"})
}

rdt_env_split_check() {
  hook::env_s_split "$1"
  HOOK_SEG_WORD_QUOTED=()
  rdt_check_segment ${HOOK_ENV_S_WORDS[@]+"${HOOK_ENV_S_WORDS[@]}"} \
    ${words[@]+"${words[@]:$2}"}
}

rdt_parse_words() {
  local j text
  local -a ev=()
  for ((j = $1; j < n; j++)); do
    if [[ -z "${words[j]}" ]] && ((${HOOK_SEG_WORD_QUOTED[j]:-0} == 1)); then
      # shellcheck disable=SC1003  # a literal backslash character, not a quote escape
      ev+=('\')
    else
      ev+=("${words[j]}")
    fi
  done
  text="${ev[*]}"
  rdt_scanned=$((rdt_scanned + ${#text}))
  ((rdt_scanned > MAX_COMMAND_LEN)) && rdt_block "eval-too-long"
  rdt_parse "$text"
}

rdt_eval_check() {
  local j
  rdt_parse_words "$1"
  for ((j = $1; j < n; j++)); do
    [[ "${words[j]}" == *\$\(* || "${words[j]}" == *\`* ]] && rdt_block "eval-subst"
  done
  return 0
}

rdt_watch_check() {
  local k=$(($1 + 1)) x=0 w j c l hit
  local -a q0=(${HOOK_SEG_WORD_QUOTED[@]+"${HOOK_SEG_WORD_QUOTED[@]}"})
  while ((k < n)); do
    w="${words[k]}"
    case "$w" in
      --)
        k=$((k + 1))
        break
        ;;
      --?*)
        l="${w#--}"
        if [[ "$l" != *=* ]]; then
          hit=""
          for c in beep color no-color differences errexit follow chgexit equexit exec help interval precise \
            no-rerun shotsdir no-title no-wrap version; do
            if [[ "$c" == "$l" ]]; then
              hit=$c
              break
            fi
            [[ "$c" == "$l"* ]] && hit+="$c "
          done
          case "${hit% }" in
            exec) x=1 ;;
            interval | equexit | shotsdir) k=$((k + 1)) ;;
            *) ;;
          esac
        fi
        ;;
      -?*)
        for ((j = 1; j < ${#w}; j++)); do
          c="${w:j:1}"
          case "$c" in
            x) x=1 ;;
            d) break ;;
            n | q | s)
              ((j + 1 < ${#w})) || k=$((k + 1))
              break
              ;;
            *) ;;
          esac
        done
        ;;
      *) break ;;
    esac
    k=$((k + 1))
  done
  ((k < n)) || return 0
  if ((x)); then
    HOOK_SEG_WORD_QUOTED=(${q0[@]+"${q0[@]:k}"})
    rdt_check_segment "${words[@]:k}"
  else
    rdt_parse_words "$k"
  fi
  HOOK_SEG_WORD_QUOTED=(${q0[@]+"${q0[@]}"})
  return 0
}
