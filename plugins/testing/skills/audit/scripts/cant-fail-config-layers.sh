# shellcheck shell=bash

cant_fail_count_config_layers() {
  local cfg_root="$1" home_resolver="$2"
  local tc_layers=0 tc_bound_home="" tc_region="" f
  local -a tc_files=("$cfg_root/docs/conventions"/testing{.yaml,.md,.local.yaml})
  if [[ -f "$home_resolver" ]]; then
    tc_bound_home="$(bash "$home_resolver" --root "$cfg_root" 2>/dev/null)" || tc_bound_home=""
    [[ -n "$tc_bound_home" ]] && tc_files+=("$cfg_root/$tc_bound_home"/testing{.yaml,.md,.local.yaml})
  fi
  for f in "$cfg_root/AGENTS.md" "$cfg_root/CLAUDE.md"; do
    [[ -f "$f" && -r "$f" ]] || continue
    IFS= read -r -d '' tc_region <"$f"
    [[ "$tc_region" == *'<!-- BEGIN GENERATED: convention-home -->'* ]] || continue
    tc_region="${tc_region#*'<!-- BEGIN GENERATED: convention-home -->'}"
    tc_region="${tc_region#*\`}"
    tc_files+=("$cfg_root/${tc_region%%\`*}"/testing{.yaml,.md,.local.yaml})
  done
  local user_cfg="${CLAUDE_CONFIG_DIR:-${HOME:+$HOME/.claude}}"
  for f in "${tc_files[@]}" \
    "$cfg_root/.claude/testing.yaml" "$cfg_root/.claude/testing.local.yaml" \
    "${user_cfg:+${user_cfg%/}/testing.yaml}"; do
    [[ -n "$f" && -f "$f" ]] && tc_layers=$((tc_layers + 1))
  done
  printf '%s' "$tc_layers"
}
