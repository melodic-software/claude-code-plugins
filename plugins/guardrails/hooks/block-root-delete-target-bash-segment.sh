# shellcheck shell=bash

[[ -n "${_RDT_MOD_BASH_SEGMENT_LOADED:-}" ]] && return 0
_RDT_MOD_BASH_SEGMENT_LOADED=1

_RDT_DIR="${BASH_SOURCE[0]%/*}"
[[ "$_RDT_DIR" == "${BASH_SOURCE[0]}" ]] && _RDT_DIR=.
# shellcheck source=block-root-delete-target-state.sh
[[ -n "${_RDT_STATE_LOADED:-}" ]] || source "$_RDT_DIR/block-root-delete-target-state.sh" || exit 70

# shellcheck disable=SC2034 # false-positive: updates rdt_cd_unknown, RDT_RU_POSIX, and rdt_deleter read by sibling bash modules
rdt_check_segment() {
  local rdt_depth=$((rdt_depth + 1))
  ((rdt_depth > MAX_SEGMENT_DEPTH)) && rdt_block "nesting-too-deep-launcher"
  ((RDT_T0 >= 0)) && rdt_deadline
  if ((rdt_depth > 1)); then
    rdt_segments=$((rdt_segments + 1))
    ((rdt_segments > MAX_SEGMENTS)) && rdt_block "too-many-readings"
  fi
  local -a words=("$@") RDT_SRC_WORDS=("$@")
  local n=$# i=0 j w base sval optarg consume_bare skip
  local abbr_forked=0

  while ((i < n)); do
    w="${words[i]}"
    if [[ "$w" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; then
      rdt_note_cdpath "$w"
      i=$((i + 1))
      continue
    fi
    case "$w" in
      '{' | '}' | '!' | then | do | else | elif | if | while | until)
        i=$((i + 1))
        continue
        ;;
      function)
        i=$((i + 2))
        continue
        ;;
      coproc)
        i=$((i + 1))
        if ((i + 1 < n)) && [[ "${words[i]}" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then
          case "${words[i + 1]}" in
            '{' | if | while | until | for | case | select | '[[') i=$((i + 1)) ;;
            *) ;;
          esac
        fi
        continue
        ;;
      *) ;;
    esac
    base="${w##*/}"
    base="${base,,}"
    base="${base%.exe}"
    consume_bare=0
    case "$base" in
      sudo | doas) optarg=" -u --user -g --group -p --prompt -C --close-from -D --chdir -r --role -t --type -T --command-timeout -U --other-user -h --host " ;;
      taskset)
        optarg=""
        consume_bare=1
        ;;
      chrt)
        optarg=" -D --sched-deadline -P --sched-period -T --sched-runtime -U --clamp-min -X --clamp-max "
        consume_bare=1
        ;;
      flock)
        optarg=" -w --wait --timeout -E --conflict-exit-code --start --length --fd "
        consume_bare=1
        ;;
      unshare) optarg=" -R --root -w --wd -S --setuid -G --setgid -l --load-interp --map-user --map-users --map-group --map-groups --owner --propagation --setgroups --monotonic --boottime --whitelist-env " ;;
      nsenter) optarg=" -t --target -N --net-socket -S --setuid -G --setgid " ;;
      numactl) optarg=" -i --interleave -w --weighted-interleave -p --preferred -P --preferred-many -c --cpubind -N --cpunodebind -C --physcpubind -m --membind -S --shm -f --file -o --offset -L --length -M --shmmode -I --shmid " ;;
      chroot)
        optarg=" --userspec --groups "
        consume_bare=1
        ;;
      setpriv) optarg=" --in""h-caps --ambient-caps --ruid --euid --rgid --egid --reuid --regid --groups --bounding-set --securebits --pdeathsig --ptracer --selinux-label --apparmor-profile --landlock-access --landlock-rule --list-landlock-rights --seccomp-filter " ;;
      prlimit) optarg=" -p --pid -o --output " ;;
      systemd-run) optarg=" -H --host -M --machine -C --capsule -u --unit -p --property --description --slice --expand-environment --service-type --uid --gid --nice --working-directory --root-directory -E --setenv --output --json --job-mode --background --path-property --socket-property --timer-property --on-active --on-boot --on-startup --on-unit-active --on-unit-inactive --on-calendar " ;;
      sg)
        j=$((i + 1))
        if ((j < n)) && [[ "${words[j]}" == - || "${words[j]}" == -l ]]; then
          ((RDT_ARM)) && rdt_cd_unknown=1
          j=$((j + 1))
        fi
        ((j < n)) && [[ "${words[j]}" != -* ]] || return 0
        j=$((j + 1))
        ((j + 1 < n)) && [[ "${words[j]}" == -c ]] && j=$((j + 1))
        ((j < n)) && rdt_parse "${words[j]}"
        return 0
        ;;
      runuser)
        ((RDT_ARM)) && rdt_note_login ${words[@]+"${words[@]:i+1}"}
        local -a ru_cmds=() ru_argv=() ru_quoted=() ru_q0=()
        local ru_u ru_cmd ru_posix ru_key ru_seen=""
        ru_q0=(${HOOK_SEG_WORD_QUOTED[@]+"${HOOK_SEG_WORD_QUOTED[@]}"})
        for ru_posix in 0 1; do
          HOOK_SEG_WORD_QUOTED=(${ru_q0[@]+"${ru_q0[@]}"})
          RDT_RU_POSIX=$ru_posix
          rdt_runuser_argv "$((i + 1))" ${words[@]+"${words[@]:i+1}"}
          RDT_RU_POSIX=0
          rdt_ru_key_to ru_key
          [[ "$ru_key" == "$ru_seen" ]] && break
          ru_seen=$ru_key
          ru_u="$RDT_RU_U"
          ru_cmds=(${RDT_RU_CMDS[@]+"${RDT_RU_CMDS[@]}"})
          ru_argv=(${RDT_RU_ARGV[@]+"${RDT_RU_ARGV[@]}"})
          ru_quoted=(${RDT_RU_QUOTED[@]+"${RDT_RU_QUOTED[@]}"})
          rdt_su_shell_run
          for ru_cmd in ${ru_cmds[@]+"${ru_cmds[@]}"}; do
            rdt_parse "$ru_cmd"
          done
          if ((ru_u)); then
            HOOK_SEG_WORD_QUOTED=(${ru_quoted[@]+"${ru_quoted[@]}"})
            ((${#ru_argv[@]})) && rdt_check_segment "${ru_argv[@]}"
          elif ((${#ru_argv[@]} > 1)); then
            HOOK_SEG_WORD_QUOTED=()
            rdt_check_segment su "${ru_argv[@]:1}"
          fi
        done
        return 0
        ;;
      env) optarg=" -u --unset -C --chdir " ;;
      timeout)
        optarg=" -s --signal -k --kill-after "
        consume_bare=1
        ;;
      nice | ionice) optarg=" -n --adjustment -c --class --classdata -p --pid " ;;
      stdbuf) optarg=" -i -o -e --input --output --error " ;;
      time) optarg=" -f --format -o --output " ;;
      exec) optarg=" -a " ;;
      command | nohup | setsid | busybox) optarg="" ;;
      *) break ;;
    esac
    i=$((i + 1))
    while ((i < n)); do
      w="${words[i]}"
      case "$w" in
        --)
          i=$((i + 1))
          if ((consume_bare && i < n)); then
            case "$base" in
              chrt) [[ "${words[i]}" =~ ^[0-9]+$ ]] && i=$((i + 1)) ;;
              timeout) [[ "${words[i]}" =~ ^[[:space:]]*[+-]?([0-9.]|[iI][nN][fF]|[nN][aA][nN]) ]] && i=$((i + 1)) ;;
              *) i=$((i + 1)) ;;
            esac
            if [[ "$base" == "flock" ]] && ((i < n)) && [[ "${words[i]}" == "-c" || "${words[i]}" == "--command" ]]; then
              ((i + 1 < n)) && rdt_parse "${words[i + 1]}"
              return 0
            fi
          fi
          break
          ;;
        -*)
          if ((RDT_ARM)); then
            rdt_note_launcher_dir "$base" "$w" "$((i + 1 < n))" "${words[i + 1]-}" \
              "${HOOK_SEG_WORD_QUOTED[i]:-0}" "${HOOK_SEG_WORD_QUOTED[i + 1]:-0}"
          fi
          if [[ "$base" == "flock" && ("$w" == "-c" || "$w" == "--command") ]]; then
            ((i + 1 < n)) && rdt_parse "${words[i + 1]}"
            return 0
          fi
          [[ "$base" == "flock" && ("$w" == "--fd" || "$w" == --fd=*) ]] && consume_bare=0
          if [[ "$base" == "env" ]]; then
            case "$w" in
              -S | --split-string)
                rdt_env_split_check "${words[i + 1]-}" "$((i + 2))"
                return 0
                ;;
              -S* | --split-string=*)
                sval="${w#-S}"
                rdt_env_split_check "${sval#--split-string=}" "$((i + 1))"
                return 0
                ;;
              --s*)
                sval="${w#--}"
                if [[ "split-string" == "${sval%%=*}"* ]]; then
                  local -a env_q=(${HOOK_SEG_WORD_QUOTED[@]+"${HOOK_SEG_WORD_QUOTED[@]}"})
                  if [[ "$w" == *=* ]]; then
                    rdt_env_split_check "${w#*=}" "$((i + 1))"
                  elif ((i + 1 < n)); then
                    rdt_env_split_check "${words[i + 1]}" "$((i + 2))"
                  fi
                  HOOK_SEG_WORD_QUOTED=(${env_q[@]+"${env_q[@]}"})
                fi
                ;;
              *) ;;
            esac
          fi
          skip=0
          if ((i + 1 < n)) && [[ "$w" == --?* && "$w" != *=* && "$optarg" != *" $w "* ]] &&
            rdt_long_takes_arg "$base" "${w#--}" "$optarg"; then
            skip=2
          elif [[ "$w" =~ ^-[A-Za-z]+$ && "$optarg" != *" $w "* ]] && rdt_short_cluster_arg "$base" "$w"; then
            skip=$((1 + RDT_SC_NEXT))
          fi
          if ((skip)); then
            if ((rdt_abbr)); then
              i=$((i + skip))
              continue
            fi
            if ((abbr_forked == 0)); then
              abbr_forked=1
              rdt_resolved_walk ${words[@]+"${words[@]}"}
            fi
          fi
          if [[ -n "$optarg" && "$optarg" == *" $w "* ]]; then
            i=$((i + 2))
          else
            i=$((i + 1))
          fi
          ;;
        *)
          ((consume_bare)) || break
          [[ "$base" == "chrt" && ! "$w" =~ ^[0-9]+$ ]] && break
          consume_bare=0
          i=$((i + 1))
          ;;
      esac
    done
  done
  ((i < n)) || return 0

  rdt_sink_check "$i"

  if hook::shell_c_operand "${words[@]:i}"; then
    rdt_parse "$HOOK_SHELL_C_OPERAND"
    return 0
  fi
  case "${words[i]}" in
    '$SHELL' | '${SHELL}' | '$BASH' | '${BASH}')
      if hook::shell_c_operand sh ${words[@]+"${words[@]:i+1}"}; then
        rdt_parse "$HOOK_SHELL_C_OPERAND"
        return 0
      fi
      ;;
    *) ;;
  esac

  if ((RDT_ARM)); then
    case "$base" in
      cd | pushd | popd)
        rdt_note_cd "$base" "$((i + 1))" ${words[@]+"${words[@]:i+1}"}
        return 0
        ;;
      export | declare | typeset | readonly | local)
        for w in ${words[@]+"${words[@]:i+1}"}; do
          rdt_note_cdpath "$w"
        done
        return 0
        ;;
      su) rdt_note_login ${words[@]+"${words[@]:i+1}"} ;;
      *) ;;
    esac
  fi

  if [[ "$base" == "su" ]]; then
    local k
    local sulong su_key su_q0=()
    su_q0=(${HOOK_SEG_WORD_QUOTED[@]+"${HOOK_SEG_WORD_QUOTED[@]}"})
    rdt_runuser_argv "$((i + 1))" ${words[@]+"${words[@]:i+1}"}
    rdt_ru_key_to su_key
    rdt_su_shell_run
    HOOK_SEG_WORD_QUOTED=(${su_q0[@]+"${su_q0[@]}"})
    RDT_RU_POSIX=1
    rdt_runuser_argv "$((i + 1))" ${words[@]+"${words[@]:i+1}"}
    RDT_RU_POSIX=0
    rdt_ru_key_to sulong
    [[ "$sulong" != "$su_key" ]] && rdt_su_shell_run
    for ((k = i + 1; k < n; k++)); do
      case "${words[k]}" in
        --?*)
          sulong="${words[k]#--}"
          sulong="${sulong%%=*}"
          if [[ -n "$sulong" && ("command" == "$sulong"* || ("${#sulong}" -ge 2 && "session-command" == "$sulong"*)) ]]; then
            if [[ "${words[k]}" == *=* ]]; then
              rdt_su_operand "${words[k]#*=}" "$((k + 1))"
            elif ((k + 1 < n)); then
              rdt_su_operand "${words[k + 1]}" "$((k + 2))"
            fi
          fi
          ;;
        -*)
          if [[ "${words[k]}" =~ ^-[A-Za-z]+$ && "${words[k]}" == *c* ]]; then
            ((k + 1 < n)) && rdt_su_operand "${words[k + 1]}" "$((k + 2))"
          fi
          if [[ "${words[k]}" =~ ^-[A-Zabd-z]*c. ]]; then
            sulong="${words[k]#-}"
            rdt_su_operand "${sulong#*c}" "$((k + 1))"
          fi
          ;;
        *) ;;
      esac
    done
    return 0
  fi

  if [[ "$base" == "eval" ]] && ((i + 1 < n)); then
    rdt_eval_check "$((i + 1))"
    return 0
  fi

  case "$base" in
    mv | truncate | shred | dd)
      rdt_content_check "$i" "$base"
      return 0
      ;;
    watch)
      rdt_watch_check "$i"
      return 0
      ;;
    ln)
      if ((RDT_ARM)); then
        rdt_load_links
        rdt_ln_note "$i"
      fi
      return 0
      ;;
    cmd)
      rdt_cmd_check "$i"
      return 0
      ;;
    python | python[0-9]* | py | pypy | pypy[0-9]* | node | nodejs | perl | perl[0-9]* | ruby | ruby[0-9]*)
      rdt_load_interp
      rdt_interp_check "$i" "$base"
      return 0
      ;;
    find)
      rdt_find_check "$i"
      return 0
      ;;
    rsync)
      rdt_rsync_check "$i"
      return 0
      ;;
    robocopy)
      rdt_robocopy_check "$i"
      return 0
      ;;
    git)
      rdt_git_worktree_check "$i"
      return 0
      ;;
    xargs)
      rdt_xargs_check "$i"
      return 0
      ;;
    parallel)
      rdt_parallel_check "$i"
      return 0
      ;;
    *) ;;
  esac

  [[ "$base" == "rm" ]] || return 0

  local recursive=0 no_preserve=0 end_of_opts=0 long
  local -a operand_idx=()
  for ((j = i + 1; j < n; j++)); do
    w="${words[j]}"
    if ((end_of_opts == 0)); then
      case "$w" in
        --)
          end_of_opts=1
          continue
          ;;
        --?*)
          long="${w#--}"
          if [[ "recursive" == "$long"* ]]; then
            recursive=1
          elif [[ "no-preserve-root" == "$long"* ]]; then
            no_preserve=1
          fi
          continue
          ;;
        -?*)
          if [[ "$w" =~ ^-[A-Za-z]+$ && "$w" == *[rR]* ]]; then
            recursive=1
          fi
          continue
          ;;
        *) ;;
      esac
    fi
    operand_idx+=("$j")
  done

  ((recursive)) || return 0
  rdt_deleter=1
  ((no_preserve)) && rdt_block "no-preserve-root"

  for j in ${operand_idx[@]+"${operand_idx[@]}"}; do
    rdt_delete_operand "${words[j]}" "${HOOK_SEG_WORD_QUOTED[j]:-0}"
  done
  return 0
}

rdt_su_operand() {
  rdt_parse "$1"
  (($2 < n)) && [[ "$1" == "--" ]] && rdt_parse "${words[$2]}"
  return 0
}

# shellcheck disable=SC2034 # false-positive: local frame variables read by rdt_segment, rdt_sink_check, and rdt_ix_heredocs
rdt_parse() {
  local rdt_feed_in="$rdt_seg_feed" rdt_prev="" rdt_flat=1 b=$'\\' t="$1" rdt_hd_n=0
  local rdt_dec_prev="${rdt_dec_feed:-0}" rdt_sink=0 rdt_text_prev="${rdt_text_feed:-}"
  local rdt_sink_lit=0 rdt_dec_wait=0
  [[ "$rdt_text_prev" == h* ]] && rdt_text_prev=""
  local rdt_bq=$'(^|[;&|(\n])[[:space:]]*((then|do|else|elif|if|while|until|!|\\{)[[:space:]]+)*`'
  local -a rdt_hd_lang=() rdt_hd_st=() rdt_hd_here=()
  local rdt_fl_text="$1" rdt_fl_all="" rdt_fl_n=0 rdt_fl_entry rdt_fl_depth=$rdt_depth rdt_fl_here="$RDT_HERE"
  rdt_here_to rdt_fl_entry "$RDT_HERE"
  [[ "$RDT_HERE" != *@* ]] || rdt_fl_entry+=" @0"
  local -a rdt_fl_lines=() rdt_fl_at=() rdt_fl_in=() rdt_fl_named=()
  local -A rdt_fl_after=()
  if [[ "$1" =~ $rdt_bq ]]; then
    if rdt_bq_quoted "$1"; then rdt_sink_lit=1; else rdt_sink=1; fi
  fi
  if [[ "$t" == *"$b"* ]]; then
    t="${t//"$b$b"/}"
    t="${t//"$b("/}"
    t="${t//"$b)"/}"
  fi
  case "$t" in
    *[\(\)\`]*)
      rdt_flat=0
      rdt_feed_in=open
      ;;
    *) ;;
  esac
  local rdt_grp=$'(^|[;&|(\n])[[:space:]]*\\{[[:space:]]'
  if [[ "$t" =~ $rdt_grp ]]; then
    rdt_flat=0
    rdt_feed_in=open
  fi
  hook::bash_parse_segments "$1" rdt_flow_segment
  ((rdt_dec_wait)) && rdt_block "decoder-sink"
  if ((${#rdt_hd_lang[@]})); then
    rdt_load_interp
    rdt_ix_heredocs "$1"
  fi
  RDT_HERE="$rdt_fl_here"
  rdt_set_add RDT_HERE "$RDT_NAMED"
  return 0
}
