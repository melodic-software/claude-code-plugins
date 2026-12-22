#!/usr/bin/env bash
# Exit: 0 every --expect met; 1 an expectation missing; 2 usage error;
#       3 could not measure (no CLI, probe failed, timeout, no Read of the trigger).

set -uo pipefail

usage() {
  cat <<'EOF'
verify-load.sh — prove a migrated instruction surface actually loads.

Usage:
  verify-load.sh --trigger <path> [--expect <file>]... [--root <dir>]
                 [--claude <path>] [--timeout <secs>] [--effort <level>]

  --effort <level>  reasoning effort passed to claude -p (low|medium|high|xhigh|max;
                    defaults to low when CLAUDE_CODE_EFFORT_LEVEL is unset)

Runs the real Claude Code CLI with an InstructionsLoaded hook attached, reads
<trigger>, and reports which instruction files actually loaded and why.

The repository under test is never modified: the hook lives in a temporary
--settings file, the probe is read-only, and the log is written outside the repo.

Output (TSV):
  LOADED    file  load_reason  trigger  globs
  EXPECTED  file  MET|MISSING
  USAGE     models  input  cache_write  cache_read  output  turns  duration_ms  effort=<level>  cli_version=<ver>
  VERDICT   PASS|FAIL|UNKNOWN  reason

Exit: 0 all expectations met; 1 an expectation missing after the probe read
      <trigger>; 2 usage error; 3 could not measure — never a pass.
EOF
}

die() {
  printf 'ERROR: %s\n' "$1" >&2
  exit 2
}

ROOT="$PWD"
TRIGGER=""
CLAUDE_BIN="claude"
PROBE_TIMEOUT=240
EFFORT=""
declare -a EFFORT_ARGS=()
declare -a EXPECT=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    --root)
      [[ $# -lt 2 ]] && die "--root needs a path"
      ROOT="$2"
      shift 2
      ;;
    --trigger)
      [[ $# -lt 2 ]] && die "--trigger needs a path"
      TRIGGER="$2"
      shift 2
      ;;
    --expect)
      [[ $# -lt 2 ]] && die "--expect needs a path"
      EXPECT+=("$2")
      shift 2
      ;;
    --claude)
      [[ $# -lt 2 ]] && die "--claude needs a path"
      CLAUDE_BIN="$2"
      shift 2
      ;;
    --timeout)
      [[ $# -lt 2 ]] && die "--timeout needs a number"
      [[ "$2" =~ ^[0-9]+$ ]] || die "--timeout must be an integer"
      PROBE_TIMEOUT="$2"
      shift 2
      ;;
    --effort)
      [[ $# -lt 2 ]] && die "--effort needs a level"
      case "$2" in
        low | medium | high | xhigh | max) EFFORT="$2" ;;
        *) die "--effort must be one of: low, medium, high, xhigh, max (got: $2)" ;;
      esac
      shift 2
      ;;
    *) die "unknown argument: $1" ;;
  esac
done

[[ -d "$ROOT" ]] || die "--root is not a directory: $ROOT"
[[ -n "$TRIGGER" ]] || die "--trigger is required"
cd "$ROOT" || die "cannot enter --root: $ROOT"
[[ -f "$TRIGGER" ]] || die "--trigger is not a readable file: $TRIGGER"

unknown() {
  printf 'VERDICT\tUNKNOWN\t%s\n' "$1"
  exit 3
}

command -v "$CLAUDE_BIN" >/dev/null 2>&1 ||
  unknown "the Claude Code CLI is not available as '$CLAUDE_BIN'; pass --claude <path>"
command -v jq >/dev/null 2>&1 ||
  unknown "jq is required to read the hook payloads"

WORK="$(mktemp -d)" || unknown "cannot create a temporary directory"
trap 'rm -rf "$WORK"' EXIT
RECORDS="$WORK/records"
mkdir -p "$RECORDS" || unknown "cannot create the record directory"
LOG="$WORK/loaded.log"
SETTINGS="$WORK/settings.json"

cat >"$SETTINGS" <<JSON
{
  "hooks": {
    "InstructionsLoaded": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "jq -c 'del(.session_id,.transcript_path,.cwd,.prompt_id)' >> '$RECORDS/rec-'\$\$'.json'"
          }
        ]
      }
    ],
    "PostToolUse": [
      {
        "matcher": "Read",
        "hooks": [
          {
            "type": "command",
            "command": "jq -c '{file_path: .tool_input.file_path}' >> '$RECORDS/read-'\$\$'.json'"
          }
        ]
      }
    ]
  }
}
JSON

# Default --effort low (claude-opus-5-6 / 2.1.354: 3/3 PASS, 0 missed Reads, 113 tok, 1,684ms p50; as of 2026-12-21,
# recheck on model/CLI/probe change; record in skills/migrate/reference/sources.md): https://github.com/melodic-software/claude-code-plugins/issues/21381#issuecomment-7931196277
if [[ -n "$EFFORT" ]]; then
  EFFORT_ARGS=(--effort "$EFFORT")
  RESOLVED_EFFORT="$EFFORT"
elif [[ -n "${CLAUDE_CODE_EFFORT_LEVEL:-}" ]]; then
  RESOLVED_EFFORT="$CLAUDE_CODE_EFFORT_LEVEL"
else
  EFFORT_ARGS=(--effort low)
  RESOLVED_EFFORT="low"
fi

detect_cli_version() {
  local bin="$CLAUDE_BIN" raw="" ver=""
  if [[ "$bin" == */* && "$bin" != /* && "$bin" != [A-Za-z]:/* ]]; then
    bin="$PWD/$bin"
  fi
  if raw="$(cd / && timeout 5 "$bin" --version </dev/null 2>/dev/null)"; then
    raw="$(printf '%s\n' "$raw" | head -n 1 | tr -d '\r')"
    if [[ "$raw" =~ ([0-9]+\.[0-9]+\.[0-9]+([+-][A-Za-z0-9._-]+)?) ]]; then
      ver="${BASH_REMATCH[1]}"
    fi
  fi
  printf '%s' "${ver:-unknown}"
}

PROMPT="Call the Read tool on the file ${TRIGGER}. This is a measurement probe: the Read call itself is the whole point, so make it yourself before you reply, do not delegate it, and do not answer from memory. After the Read returns, reply with exactly the word DONE and nothing else."

rc=0
timeout "$PROBE_TIMEOUT" "$CLAUDE_BIN" -p "$PROMPT" \
  --tools Read --strict-mcp-config --permission-mode dontAsk \
  --settings "$SETTINGS" --allowedTools Read --disallowedTools Agent \
  ${EFFORT_ARGS[@]+"${EFFORT_ARGS[@]}"} \
  --output-format json >"$WORK/out.txt" 2>"$WORK/err.txt" || rc=$?
((rc == 124)) && unknown "the probe timed out after ${PROBE_TIMEOUT}s"
if ((rc != 0)); then
  err_head="$(head -c 200 "$WORK/err.txt" | tr '\n' ' ')"
  (($(wc -c <"$WORK/err.txt") > 200)) && err_head+=" [stderr cut at 200 bytes]"
  unknown "the CLI exited $rc: $err_head"
fi

CLI_VERSION="$(detect_cli_version)"
jq -r --arg effort "effort=$RESOLVED_EFFORT" --arg cli_version "cli_version=$CLI_VERSION" \
  'select(.type == "result") | [
    "USAGE",
    ((.modelUsage // {}) | keys | join(",") | if . == "" then "?" else . end),
    (.usage.input_tokens // 0),
    (.usage.cache_creation_input_tokens // 0),
    (.usage.cache_read_input_tokens // 0),
    (.usage.output_tokens // 0),
    (.num_turns // 0),
    (.duration_ms // 0),
    $effort,
    $cli_version
  ] | @tsv' "$WORK/out.txt" 2>/dev/null | tr -d '\r'

cat "$RECORDS"/rec-*.json >"$LOG" 2>/dev/null

[[ -s "$LOG" ]] ||
  unknown "the InstructionsLoaded hook produced no records; the CLI may not support it here"

jq -r '[
    (.file_path // "?"),
    (.load_reason // "?"),
    (.trigger_file_path // "-"),
    ((.globs // ["-"]) | join(","))
  ] | @tsv' "$LOG" 2>/dev/null | tr -d '\r' | LC_ALL=C sort -u | sed 's|^|LOADED\t|'

MISSING=0
if ((${#EXPECT[@]} > 0)); then
  loaded_files="$(jq -r '.file_path // empty' "$LOG" 2>/dev/null | tr -d '\r')"
  for want in "${EXPECT[@]}"; do
    want_norm="${want#./}"
    want_norm="${want_norm//\\//}"
    state=MISSING
    while IFS= read -r loaded; do
      [[ -n "$loaded" ]] || continue
      loaded="${loaded//\\//}"
      if [[ "$loaded" == "$want_norm" || "$loaded" == */"$want_norm" ]]; then
        state=MET
        break
      fi
    done <<<"$loaded_files"
    printf 'EXPECTED\t%s\t%s\n' "$want" "$state"
    [[ "$state" == MET ]] || MISSING=$((MISSING + 1))
  done
fi

if ((MISSING > 0)); then
  trigger_norm="${TRIGGER#./}"
  trigger_norm="${trigger_norm//\\//}"
  read_ok=0
  while IFS= read -r read_path; do
    [[ -n "$read_path" ]] || continue
    read_path="${read_path//\\//}"
    if [[ "$read_path" == "$trigger_norm" || "$read_path" == */"$trigger_norm" ]]; then
      read_ok=1
      break
    fi
  done < <(cat "$RECORDS"/read-*.json 2>/dev/null | jq -r '.file_path // empty' 2>/dev/null | tr -d '\r')
  ((read_ok)) ||
    unknown "the probe session never called Read on $TRIGGER, so $MISSING unmet expectation(s) were not measured"
  printf 'VERDICT\tFAIL\t%d expected surface(s) did not load on reading %s\n' "$MISSING" "$TRIGGER"
  exit 1
fi

printf 'VERDICT\tPASS\tevery expected surface loaded on reading %s\n' "$TRIGGER"
exit 0
