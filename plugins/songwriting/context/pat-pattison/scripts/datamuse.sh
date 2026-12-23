#!/usr/bin/env bash
# Datamuse API helper for /songwriting:rhyme (Pat Pattison method).
# https://www.datamuse.com/api/ requires an API key in every request from 2027-02-01.

{ set +x; } 2>/dev/null
set -euo pipefail

MODE="${1:-}"
shift || true
ARG="${*:-}"

usage() {
  cat >&2 <<'EOF'
Datamuse API helper for /songwriting:rhyme: word lists as TSV (word, score, syllables, tags) by score.
API: https://www.datamuse.com/api/ (an API key is required from 2027-02-01).

Usage:
  datamuse.sh rhyme    <word>       perfect rhymes
  datamuse.sh near     <word>       near rhymes
  datamuse.sh cons     <word>       consonance
  datamuse.sh syn      <word>       synonyms
  datamuse.sh ant      <word>       antonyms
  datamuse.sh trg      <word>       semantic-field triggers
  datamuse.sh jja      <noun>       adjectives describing the noun
  datamuse.sh jjb      <adj>        nouns described by the adjective
  datamuse.sh means    <phrase>     reverse dictionary
  datamuse.sh sounds   <word>       sounds-like
  datamuse.sh pattern  <pattern>    letter pattern, e.g. t???t
  datamuse.sh syllables <word>      syllable count
  datamuse.sh family   <word>       near rhymes and consonance combined
  LIMIT=<n>                         results per request (default 25)
  DATAMUSE_API_KEY=<key>            Datamuse API key, read from the environment only

Examples:
  datamuse.sh rhyme lonely
  LIMIT=50 datamuse.sh near grief

Exit codes:
  0  success
  1  usage error
  3  API key missing once Datamuse requires one (2027-02-01), or malformed
  4  request failed: curl or jq missing, transport or HTTP error, or unparsable reply
On 3 or 4, one line goes to stderr and nothing to stdout; callers fall back without Datamuse.
EOF
}

KEY_REQUIRED_FROM=20270201
EXIT_KEY=3
EXIT_REQUEST=4

die() {
  printf 'datamuse.sh: %s\n' "$2" >&2
  exit "$1"
}

TSV_FILTER='.[] | [.word, (.score // 0), (.numSyllables // 0), ((.tags // []) | join(","))] | @tsv'

check_key() {
  local key="${DATAMUSE_API_KEY:-}"
  if [[ -n "$key" ]]; then
    [[ ${#key} -le 256 && "$key" =~ ^[A-Za-z0-9._~+/=-]+$ ]] ||
      die "$EXIT_KEY" "DATAMUSE_API_KEY is malformed (expected 1-256 URL-safe characters, no spaces)"
    return 0
  fi
  local today
  today="$(date -u +%Y%m%d)"
  if [[ "$today" =~ ^[0-9]{8}$ && "$today" -ge "$KEY_REQUIRED_FROM" ]]; then
    die "$EXIT_KEY" "DATAMUSE_API_KEY is not set; Datamuse requires an API key from ${KEY_REQUIRED_FROM:0:4}-${KEY_REQUIRED_FROM:4:2}-${KEY_REQUIRED_FROM:6:2}"
  fi
}

# https://www.datamuse.com/api/ documents no key transport yet, so the key is not sent. When it
# does, pass the key through stdin or a file (curl --config -), never as a command-line argument.
fetch() {
  local rc=0
  FETCHED="$(curl -fsSg "https://api.datamuse.com/words?$1&md=s&max=$max" 2>/dev/null)" || rc=$?
  [[ $rc -eq 0 ]] || die "$EXIT_REQUEST" "request failed (curl exit $rc)"
}

to_tsv() {
  local reply="$1" out
  shift
  out="$(printf '%s' "$reply" | jq -r "$@" 2>/dev/null)" || die "$EXIT_REQUEST" "unparsable reply from Datamuse"
  [[ -z "$out" ]] || printf '%s\n' "$out"
}

if [[ "$MODE" == "-h" || "$MODE" == "--help" ]]; then
  usage
  exit 0
fi

if [[ -z "$MODE" || -z "$ARG" ]]; then
  usage
  exit 1
fi

case "$MODE" in
  rhyme) param=rel_rhy ;;
  near) param=rel_nry ;;
  cons) param=rel_cns ;;
  syn | ant | trg | jja | jjb) param="rel_$MODE" ;;
  means) param=ml ;;
  sounds) param=sl ;;
  pattern | syllables) param=sp ;;
  family) param="" ;;
  *)
    echo "unknown mode: $MODE" >&2
    usage
    exit 1
    ;;
esac

max="${LIMIT:-25}"
if [[ ! "$max" =~ ^[0-9]{1,4}$ ]]; then
  echo "LIMIT must be a whole number of at most four digits" >&2
  exit 1
fi

command -v curl >/dev/null 2>&1 || die "$EXIT_REQUEST" "curl is not installed"
command -v jq >/dev/null 2>&1 || die "$EXIT_REQUEST" "jq is not installed"
check_key

word="$(jq -rn --arg w "$ARG" '$w | @uri')"
word="${word//%20/+}"

if [[ "$MODE" == family ]]; then
  fetch "rel_nry=$word"
  near="$FETCHED"
  fetch "rel_cns=$word"
  to_tsv "$near $FETCHED" -s "add | unique_by(.word) | sort_by(-(.score // 0)) | $TSV_FILTER"
  exit 0
fi

[[ "$MODE" != syllables ]] || max=5
fetch "$param=$word"
to_tsv "$FETCHED" "$TSV_FILTER"
