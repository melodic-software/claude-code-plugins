# shellcheck shell=bash
# shellcheck disable=SC2154 # outside-limit: ShellCheck reads this file alone; lane-launcher.sh sets these before it calls these functions

PROBLEM_LANES=""
load_problem_lanes() {
  PROBLEM_LANES="$(bash "$PROBLEM_READER" read --root "$REPO" 2>/dev/null |
    jq -r 'select(.source == "lane-problems") | .lane' 2>/dev/null | tr -d '\r')"
}

print_lane_problems() {
  local loop_name="${LANE_STAGE##*:}" count
  count="$(grep -cxF -e "$LANE_NAME" -e "${loop_name:-$LANE_NAME}" <<<"$PROBLEM_LANES")"
  ((count > 0)) && info "    problems: $count (.claude/lane-problems/)"
  return 0
}

_status_one() {
  local sid state="stopped"
  sid="$(running_session_id "$LANE_NAME")"
  [[ -n "$sid" ]] && state="running"
  local pflag=""
  [[ -f "$LANE_PROMPT_PATH" ]] || pflag=" [prompt MISSING]"
  printf '  %-12s %-8s %-8s %-8s %s%s\n' \
    "$LANE_NAME" "${LANE_MODEL:-–}" "${LANE_EFFORT:-–}" "$state" "${sid:-–}" "$pflag"
  peek_execution_target
  resolve_lane_target "$LANE_STAGE"
  print_lane_mods "$LANE_SETTINGS" "$LANE_TARGET"
  print_lane_problems
}

action_status() {
  info "== lanes: status =="
  probe_machine_mods
  load_problem_lanes
  printf '  %-12s %-8s %-8s %-8s %s\n' "LANE" "MODEL" "EFFORT" "STATE" "SESSION"
  for_each_lane _status_one
}
