# shellcheck shell=bash

own_plugin_data_dir() {
  local seg="${CLAUDE_PLUGIN_DATA:-}"
  seg="${seg%[/\\]}"
  seg="${seg##*[/\\]}"
  [[ "$seg" == harness-ops || "$seg" == harness-ops-* ]] && printf '%s' "$CLAUDE_PLUGIN_DATA"
}
