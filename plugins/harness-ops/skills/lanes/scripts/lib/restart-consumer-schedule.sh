# Sourced by restart-consumer.sh: OS scheduler registration and tick-script generation.
# shellcheck shell=bash
# shellcheck disable=SC2154 # variables are declared in restart-consumer.sh before sourcing

tick_script_path() { printf '%s/%s/restart-consumer-tick.sh' "$(resolve_data_dir)" "$(repo_marker_key)"; }

write_tick_script() {
  local script="$1" tmp
  local -a args=(run --repo "$REPO" --data-dir "$DATA_DIR_OVERRIDE")
  [[ -n "$CONFIG" ]] && args+=(--config "$CONFIG")
  [[ -n "$TARGET_REPO" ]] && args+=(--target-repo "$TARGET_REPO")
  [[ -n "$APP_SLUG" ]] && args+=(--app-slug "$APP_SLUG")
  [[ -n "$MODEL" ]] && args+=(--model "$MODEL")
  [[ -n "$EFFORT" ]] && args+=(--effort "$EFFORT")
  if ! mkdir -p "$(dirname "$script")" 2>/dev/null; then
    err "cannot create $(dirname "$script")"
    return 1
  fi
  local frozen_path="" entry candidate
  local -a path_entries bound=()
  IFS=: read -r -a path_entries <<<"$PATH"
  for entry in "${path_entries[@]}"; do
    [[ "$entry" == /* ]] && frozen_path+="${frozen_path:+:}$entry"
  done
  for candidate in timeout gtimeout; do
    if command -v "$candidate" >/dev/null 2>&1 &&
      grep -Fq -- '--kill-after' < <("$candidate" --help 2>&1); then
      bound=("$candidate" --signal=TERM --kill-after=2s "${TICK_PROBE_TIMEOUT_S}s")
      break
    fi
  done
  tmp="$script.tmp.$$"
  if {
    printf '#!/usr/bin/env bash\n'
    printf '# Written by restart-consumer.sh print-schedule --write-script. Write it\n'
    printf '# again the same way after the lane config, telemetry repo or App slug changes.\n'
    printf 'export PATH=%q\n' "$frozen_path"
    printf 'repo=%q\n' "$REPO"
    printf 'probe_timeout_s=%q\n' "$TICK_PROBE_TIMEOUT_S"
    printf 'bound=('
    ((${#bound[@]})) && printf '%q ' "${bound[@]}"
    printf ')\n'
    cat <<'RESOLVE'
list="$(cd "$repo" && "${bound[@]}" claude plugin list --json 2>/dev/null)"
rc=$?
if ((rc == 124 || rc == 137)); then
  printf 'restart-consumer tick: claude plugin list --json gave no answer within %s s for %s\n' "$probe_timeout_s" "$repo" >&2
  exit 4
fi
root="$(printf '%s' "$list" | tr -d '\r' |
  jq -r 'first(.[]? | select(type == "object" and (.id // "" | startswith("harness-ops@")) and .enabled == true) | .installPath // empty) // empty' 2>/dev/null | tr -d '\r')"
script="$root/skills/lanes/scripts/restart-consumer.sh"
if [[ -z "$root" || ! -f "$script" ]]; then
  printf 'restart-consumer tick: claude plugin list --json names no enabled harness-ops install for %s\n' "$repo" >&2
  exit 4
fi
cd "$repo" || exit 4
RESOLVE
    # shellcheck disable=SC2016 # "$script" expands when the tick script runs
    printf 'exec bash "$script"'
    printf ' %q' "${args[@]}"
    printf '\n'
  } >"$tmp" 2>/dev/null && chmod +x "$tmp" 2>/dev/null && mv -f "$tmp" "$script" 2>/dev/null; then
    info "wrote $script"
    return 0
  fi
  rm -f "$tmp" 2>/dev/null
  err "cannot write $script"
  return 1
}

action_print_schedule() {
  local claude_bin bash_bin tick run_cmd win_repo win_claude win_bash win_tick opts perm_flags claude_flags scheduled_effort
  opts=""
  claude_flags=""
  scheduled_effort="${EFFORT:-$DEFAULT_EFFORT}"
  [[ -n "$CONFIG" ]] && opts+=" --config $CONFIG"
  [[ -n "$TARGET_REPO" ]] && opts+=" --target-repo $TARGET_REPO"
  [[ -n "$APP_SLUG" ]] && opts+=" --app-slug $APP_SLUG"
  if [[ -n "$MODEL" ]]; then
    opts+=" --model $MODEL"
    claude_flags+=" --model $MODEL"
  fi
  opts+=" --effort $scheduled_effort"
  claude_flags+=" --effort $scheduled_effort"
  if ((WRITE_SCRIPT)); then
    if [[ -z "$DATA_DIR_OVERRIDE" ]]; then
      err "--write-script needs --data-dir (the skill passes its resolved CLAUDE_PLUGIN_DATA); a second data directory would split the circuit-breaker ledger"
      exit 3
    fi
    write_tick_script "$(tick_script_path)" || exit 4
  fi
  tick="$(tick_script_path)"
  [[ -f "$tick" ]] || warn "no tick script at $tick yet; write it with --write-script"
  claude_bin="$(command -v claude 2>/dev/null)" || claude_bin="claude"
  bash_bin="$(command -v bash 2>/dev/null)" || bash_bin="bash"
  win_repo="$(cygpath -w "$REPO" 2>/dev/null)" || win_repo="$REPO"
  win_claude="$(cygpath -w "$claude_bin" 2>/dev/null)" || win_claude="$claude_bin"
  win_bash="$(cygpath -w "$bash_bin" 2>/dev/null)" || win_bash="$bash_bin"
  win_tick="$(cygpath -w "$tick" 2>/dev/null)" || win_tick="$tick"
  perm_flags="--permission-mode auto"
  detect_cli_version
  if [[ "$CLI_VERSION_CACHE" != "unknown" ]] && awk -v a="$CLI_VERSION_CACHE" -v b="$PERMISSION_PROMPTS_MIN_VERSION" 'BEGIN {
    split(a, x, "."); split(b, y, ".")
    for (i = 1; i <= 3; i++) { if (x[i] + 0 != y[i] + 0) exit !(x[i] + 0 > y[i] + 0) }
  }'; then
    perm_flags+=" --permission-prompts none"
  fi
  run_cmd="claude -p \"/harness-ops:lanes consume-restarts run${opts}\" ${perm_flags}${claude_flags} --output-format text"

  cat <<EOF
Registering the schedule is an OPERATOR action — this script never performs it.
Run one of the commands below yourself.

The reader is driven by an OS-level scheduler on purpose: it exists to survive
exactly the cases nothing inside the harness can — a crashed lane, a harness
restart, a reboot. Poll interval: every ${INTERVAL_MINUTES} minutes.

Repo:   $REPO

== Tick script (no model turn) ==

  The reader is a deterministic script, so the tick script runs it with no
  model turn and the scheduler records the reader's own exit code. The tick
  finds the installed harness-ops with 'claude plugin list --json' at each
  run, so a plugin update needs no re-registration. Write it with
  'consume-restarts print-schedule --write-script' through the skill, which
  passes the data directory; write it again after the lane config, telemetry
  repo or App slug changes.

Tick:   $tick

  Windows, from cmd.exe (remove with the schtasks /Delete lines below):

schtasks /Create /TN "$TASK_NAME" /SC MINUTE /MO ${INTERVAL_MINUTES} /F /RU "%USERNAME%" /IT /RL LIMITED /TR "\"$win_bash\" \"$win_tick\""
schtasks /Create /TN "$TASK_NAME (logon)" /SC ONLOGON /F /RU "%USERNAME%" /IT /RL LIMITED /TR "\"$win_bash\" \"$win_tick\""

  cron:

*/${INTERVAL_MINUTES} * * * * '$bash_bin' '$tick'

== Headless skill form (a paid model turn every tick) ==

  Each tick is a model turn, and the scheduler records claude's own exit
  status, not the reader's.

claude: $claude_bin
resolved: model=$(resolved_model) effort=${CLAUDE_CODE_EFFORT_LEVEL:-$scheduled_effort} cli_version=$CLI_VERSION_CACHE
Reader: $run_cmd

== Windows — Task Scheduler (current user, no elevation, no stored password) ==

  Run each schtasks line below from cmd.exe, on one line as printed (the
  ClaudeCodeOtelPrune precedent's form; %USERNAME% and the \\" escaping are
  cmd.exe syntax). NOT from Git Bash: MSYS path conversion rewrites /-style
  options — 'schtasks /Query' becomes an invalid 'C:/Program Files/Git/Query'.

schtasks /Create /TN "$TASK_NAME" /SC MINUTE /MO ${INTERVAL_MINUTES} /F /RU "%USERNAME%" /IT /RL LIMITED /TR "cmd /c cd /d \"$win_repo\" && \"$win_claude\" -p \"/harness-ops:lanes consume-restarts run${opts}\" ${perm_flags}${claude_flags} --output-format text"

  /IT runs the task only while that user is logged on, so the CLI reads the
  credentials already in the user profile: no stored password, no elevation.
  schtasks has no working-directory flag, hence the 'cmd /c cd /d' wrapper.

  Cold start after a reboot — add a logon trigger alongside the poll:

schtasks /Create /TN "$TASK_NAME (logon)" /SC ONLOGON /F /RU "%USERNAME%" /IT /RL LIMITED /TR "cmd /c cd /d \"$win_repo\" && \"$win_claude\" -p \"/harness-ops:lanes consume-restarts run${opts}\" ${perm_flags}${claude_flags} --output-format text"

  Remove both (also from cmd.exe):

schtasks /Delete /TN "$TASK_NAME" /F
schtasks /Delete /TN "$TASK_NAME (logon)" /F

== macOS (launchd user agent) / Linux (systemd --user timer, or cron) ==

  Same command on the same interval. cron form:

*/${INTERVAL_MINUTES} * * * * cd '$REPO' && '$claude_bin' -p '/harness-ops:lanes consume-restarts run${opts}' ${perm_flags}${claude_flags} --output-format text
EOF
}
