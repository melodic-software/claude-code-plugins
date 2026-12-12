#!/usr/bin/env bash
set -uo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
review-verdict.sh: decide one finding from its two placement-reviewer replies.

Usage: review-verdict.sh --finding '<owner/name> IP-<n>' --loading <file> --truth <file>

Each file holds one reviewer's reply verbatim. A reply counts only when it is
exactly the two-line block agent-review.md "The verdict" fixes, optionally inside
one code fence:

  <owner/name> IP-<n> <loading|truth> <accept|decline>
  Evidence: <non-empty>

naming this finding and the file's own lens. Anything else (another finding, the
wrong lens, extra lines, no evidence, control or bidi characters) is void.

Prints one word: accepted (both accept), pending (a valid decline), or void
(any reply void), then one line per reply that is not an accept.
Exit: 0 accepted; 1 pending or void; 2 usage.
EOF
}

FINDING="" LOADING="" TRUTH=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    --finding | --loading | --truth)
      [[ $# -ge 2 ]] || {
        echo "review-verdict: $1 needs a value" >&2
        exit 2
      }
      case "$1" in
        --finding) FINDING="$2" ;;
        --loading) LOADING="$2" ;;
        *) TRUTH="$2" ;;
      esac
      shift 2
      ;;
    *)
      echo "review-verdict: unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [[ -z "$LOADING" || -z "$TRUTH" ]]; then
  echo "review-verdict: --loading and --truth are both required" >&2
  exit 2
fi
if [[ ! "$FINDING" =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+\ IP-[0-9]+$ ]]; then
  echo "review-verdict: --finding must be '<owner/name> IP-<n>' (got: $FINDING)" >&2
  exit 2
fi

BIDI=($'\xe2\x80\x8e' $'\xe2\x80\x8f' $'\xe2\x80\xaa' $'\xe2\x80\xab' $'\xe2\x80\xac'
  $'\xe2\x80\xad' $'\xe2\x80\xae' $'\xe2\x81\xa6' $'\xe2\x81\xa7' $'\xe2\x81\xa8'
  $'\xe2\x81\xa9' $'\xd8\x9c')
CTRL=$'[\x01-\x08\x0b-\x1f\x7f]'

judge() {
  local file="$1" lens="$2" line b lines=()
  DECISION="" REASON=""
  if [[ ! -f "$file" || ! -r "$file" ]]; then
    REASON="reply unreadable"
    return 1
  fi
  if [[ "$(tr -d '\000' <"$file" | wc -c)" -ne "$(wc -c <"$file")" ]]; then
    REASON="reply holds a NUL byte"
    return 1
  fi
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    # shellcheck disable=SC2053  # CTRL is a bracket expression on purpose
    if [[ "$line" == *$CTRL* ]]; then
      REASON="reply holds a control character"
      return 1
    fi
    for b in "${BIDI[@]}"; do
      if [[ "$line" == *"$b"* ]]; then
        REASON="reply holds a bidi control character"
        return 1
      fi
    done
    lines+=("${line%"${line##*[![:space:]]}"}")
  done <"$file"
  while [[ ${#lines[@]} -gt 0 && -z "${lines[0]}" ]]; do lines=("${lines[@]:1}"); done
  while [[ ${#lines[@]} -gt 0 && -z "${lines[${#lines[@]} - 1]}" ]]; do
    unset 'lines[${#lines[@]}-1]'
  done
  if [[ ${#lines[@]} -eq 4 && "${lines[0]}" =~ ^\`\`\`[a-z]*$ && "${lines[3]}" == '```' ]]; then
    lines=("${lines[1]}" "${lines[2]}")
  fi
  if [[ ${#lines[@]} -ne 2 ]]; then
    REASON="reply is ${#lines[@]} line(s), not the two-line verdict block"
    return 1
  fi
  case "${lines[0]}" in
    "$FINDING $lens accept") DECISION=accept ;;
    "$FINDING $lens decline") DECISION=decline ;;
    *)
      REASON="first line is not '$FINDING $lens <accept|decline>'"
      return 1
      ;;
  esac
  local ev="${lines[1]#Evidence:}"
  ev="${ev#"${ev%%[![:space:]]*}"}"
  if [[ "${lines[1]}" != Evidence:* || -z "$ev" ]]; then
    REASON="no evidence"
    DECISION=""
    return 1
  fi
  case "$(printf '%s' "$ev" | tr '[:upper:]' '[:lower:]')" in
    — | - | none | n/a | tbd)
      REASON="placeholder evidence"
      DECISION=""
      return 1
      ;;
    *) ;;
  esac
  return 0
}

VERDICT=accepted
DETAILS=()
for lens in loading truth; do
  if [[ $lens == loading ]]; then file="$LOADING"; else file="$TRUTH"; fi
  if judge "$file" "$lens"; then
    if [[ $DECISION == decline ]]; then
      [[ $VERDICT == void ]] || VERDICT=pending
      DETAILS+=("$lens: decline")
    fi
  else
    VERDICT=void
    DETAILS+=("$lens: void: $REASON")
  fi
done

printf '%s\n' "$VERDICT"
[[ ${#DETAILS[@]} -eq 0 ]] || printf '%s\n' "${DETAILS[@]}"
[[ $VERDICT == accepted ]]
