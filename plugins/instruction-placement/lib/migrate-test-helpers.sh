# shellcheck shell=bash

# shellcheck source=plugins/instruction-placement/lib/test-helpers.sh
source "$(dirname "${BASH_SOURCE[0]}")/test-helpers.sh"

UNKNOWN_COMMANDS="$(mktemp)"
# shellcheck disable=SC2329 # bash invokes this by name when a command is not found
command_not_found_handle() {
  printf '%s\n' "$1" >>"$UNKNOWN_COMMANDS"
  printf 'FAIL: unknown command in the suite: %s\n' "$1"
  printf '      a helper is missing or misspelled; the check it belonged to did not run\n'
  return 127
}
