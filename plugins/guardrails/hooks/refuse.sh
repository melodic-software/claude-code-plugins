# shellcheck shell=bash

HOOK_REFUSE_PENDING=()

hook::display_unsafe() {
  local LC_ALL=C s="$1"
  [[ "$s" == *[$'\x01'-$'\x08'$'\x0a'-$'\x1f'$'\x7f']* ]] && return 0
  [[ "$s" == *$'\xc2'[$'\x80'-$'\x9f'$'\xad']* ]] && return 0
  [[ "$s" == *$'\xcd\x8f'* ]] && return 0
  [[ "$s" == *$'\xd8'[$'\x80'-$'\x85'$'\x9c']* ]] && return 0
  [[ "$s" == *$'\xdb\x9d'* || "$s" == *$'\xdc\x8f'* ]] && return 0
  [[ "$s" == *$'\xe0\xa2'[$'\x90'$'\x91']* || "$s" == *$'\xe0\xa3\xa2'* ]] && return 0
  [[ "$s" == *$'\xe1\x85'[$'\x9f'$'\xa0']* ]] && return 0
  [[ "$s" == *$'\xe1\x9e'[$'\xb4'$'\xb5']* ]] && return 0
  [[ "$s" == *$'\xe1\xa0'[$'\x8b'-$'\x8f']* ]] && return 0
  [[ "$s" == *$'\xe2\x80'[$'\x8b'-$'\x8f'$'\xa8'-$'\xae']* ]] && return 0
  [[ "$s" == *$'\xe2\x81'[$'\xa0'-$'\xaf']* ]] && return 0
  [[ "$s" == *$'\xe3\x85\xa4'* ]] && return 0
  [[ "$s" == *$'\xef\xb8'[$'\x80'-$'\x8f']* ]] && return 0
  [[ "$s" == *$'\xef\xbb\xbf'* || "$s" == *$'\xef\xbe\xa0'* ]] && return 0
  [[ "$s" == *$'\xef\xbf'[$'\xb0'-$'\xbb']* ]] && return 0
  [[ "$s" == *$'\xf0\x91\x82\xbd'* || "$s" == *$'\xf0\x91\x83\x8d'* ]] && return 0
  [[ "$s" == *$'\xf0\x93\x90'[$'\xb0'-$'\xbf']* ]] && return 0
  [[ "$s" == *$'\xf0\x9b\xb2'[$'\xa0'-$'\xa3']* ]] && return 0
  [[ "$s" == *$'\xf0\x9d\x85'[$'\xb3'-$'\xba']* ]] && return 0
  [[ "$s" == *$'\xf3\xa0'[$'\x80'-$'\xbf']* ]] && return 0
  [[ "$s" == *$'\xc2\xa0'* || "$s" == *$'\xe1\x9a\x80'* || "$s" == *$'\xe3\x80\x80'* ]] && return 0
  [[ "$s" == *$'\xe2\x80'[$'\x80'-$'\x8a'$'\xaf']* || "$s" == *$'\xe2\x81\x9f'* ]] && return 0
  [[ "$s" == *$'\xee'* || "$s" == *$'\xef'[$'\x80'-$'\xa3']* ]] && return 0
  [[ "$s" == *$'\xf3'[$'\xb0'-$'\xbf']* || "$s" == *$'\xf4'* ]] && return 0
  return 1
}

hook::refuse() {
  printf '%s\n' "$1" >&2
  if hook::display_unsafe "${HOOK_REFUSE_COMMAND-}"; then
    printf '%s\n' \
      'Do not retry it another way. A fix this message names is allowed. The command holds characters that cannot be shown safely, so it is not repeated for the owner to run.' >&2
  elif [[ "${TOOL_NAME-}" == PowerShell ]]; then
    printf '%s\n' \
      'Do not retry it another way. A fix this message names is allowed. If it is still needed, ask the owner to run it themselves in PowerShell:' \
      "${HOOK_REFUSE_COMMAND-}" >&2
  else
    printf '%s\n' \
      'Do not retry it another way. A fix this message names is allowed. If it is still needed, ask the owner to run it themselves with the ! prefix:' \
      "! ${HOOK_REFUSE_COMMAND-}" >&2
  fi
  exit 2
}

hook::refuse_queue() {
  local __rf_r
  for __rf_r in ${HOOK_REFUSE_PENDING[@]+"${HOOK_REFUSE_PENDING[@]}"}; do
    [[ "$__rf_r" == "$1" ]] && return 0
  done
  HOOK_REFUSE_PENDING+=("$1")
  _GAB_POSTURE=closed
}

hook::refuse_flush() {
  ((${#HOOK_REFUSE_PENDING[@]})) || return 0
  local __rf_all="" __rf_r
  for __rf_r in "${HOOK_REFUSE_PENDING[@]}"; do
    __rf_all+="${__rf_all:+$'\n\n'}$__rf_r"
  done
  hook::refuse "$__rf_all"
}
