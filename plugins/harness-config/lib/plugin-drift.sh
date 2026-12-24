# shellcheck shell=bash
# shellcheck disable=SC2034 # false-positive: read by the scripts that source this file

REMEDIATION_RENAME_FILE="replace the key in this file, or open a Claude Code session in this checkout and commit the rewrite it makes"
REMEDIATION_REMOVED_FILE="remove the key from this file, or open a Claude Code session in this checkout and commit the rewrite it makes"
REMEDIATION_MANAGED="update managed enabledPlugins"

settings_file_is_managed() {
  local base parent
  base=$(basename -- "$1")
  parent=$(basename -- "$(dirname -- "$1")")
  [[ "$base" == "managed-settings.json" || "$base" == "remote-settings.json" || "$parent" == "managed-settings.d" ]]
}
