# shellcheck shell=bash

hook::display_unsafe() {
  local LC_ALL=C s="$1"
  [[ "$s" == *[$'\x01'-$'\x08'$'\x0a'-$'\x1f'$'\x7f']* ]] && return 0
  [[ "$s" == *$'\xc2'[$'\x80'-$'\x9f']* ]] && return 0
  [[ "$s" == *$'\xe2\x80'[$'\x8b'-$'\x8f'$'\xaa'-$'\xae']* ]] && return 0
  [[ "$s" == *$'\xe2\x81'[$'\xa6'-$'\xa9']* ]] && return 0
  [[ "$s" == *$'\xef\xbb\xbf'* ]] && return 0
  return 1
}

hook::refuse() {
  printf '%s\n' "$1" >&2
  if hook::display_unsafe "${HOOK_REFUSE_COMMAND-}"; then
    printf '%s\n' \
      'Do not retry it another way. The command holds characters that cannot be shown safely, so it is not repeated for the owner to run.' >&2
  elif [[ "${TOOL_NAME-}" == PowerShell ]]; then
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
