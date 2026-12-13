# shellcheck shell=bash

hook::refuse() {
  printf '%s\n' "$1" >&2
  if [[ "${TOOL_NAME-}" == PowerShell ]]; then
    printf '%s\n' \
      'Do not retry it another way. If it is still needed, ask the owner to run it themselves in PowerShell:' \
      "${HOOK_REFUSE_COMMAND-}" >&2
  else
    printf '%s\n' \
      'Do not retry it another way. If it is still needed, ask the owner to run it themselves with the ! prefix:' \
      "! ${HOOK_REFUSE_COMMAND-}" >&2
  fi
  exit 2
}
