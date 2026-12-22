#!/usr/bin/env bash
# Exit: 0 the experiment ran; 2 usage error; 3 could not measure.

set -uo pipefail

TRIALS=6
CLAUDE_BIN=""
KEEP=0
FILLER_SECTIONS=24
EFFORT=""
# Default effort: medium (claude-opus-5-6 / 2.1.354, 2026-12-21: 6/6 ctrl & 6/6 trt, 6/6 match vs high, 50.49s vs 50.08s):
# https://github.com/melodic-software/claude-code-plugins/issues/21381#issuecomment-7931196277
DEFAULT_EFFORT="medium"

usage() {
  cat <<'EOF'
adherence-experiment.sh — measure whether path-scoping improves adherence.

Usage:
  adherence-experiment.sh [--trials N] [--filler N] [--claude <path>] [--effort LEVEL] [--keep]

  --trials N     runs per arm (default 6; 2 model calls per trial pair)
  --filler N     filler sections per half of the control file (default 24,
                 giving a ~250-line AGENTS.md); raise it to test for an
                 adherence effect that appears only at much greater bloat
  --claude PATH  Claude Code CLI to drive
  --effort LEVEL effort level passed to claude --effort (low|medium|high|xhigh|max; default: CLAUDE_CODE_EFFORT_LEVEL or medium)
  --keep         leave the fixture and transcripts on disk for inspection

Arm A puts the convention in a ~250-line always-loaded AGENTS.md.
Arm B puts the identical text in a path-scoped rule for **/*.cs.
Both arms edit an existing .cs file, so the rule loads before the edit.

Reports raw compliance counts per arm. Small N: directional only.

Exit: 0 ran; 2 usage error; 3 could not measure.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    --trials | --filler)
      [[ $# -lt 2 ]] && {
        printf 'ERROR: %s needs a number\n' "$1" >&2
        exit 2
      }
      [[ "$2" =~ ^[0-9]+$ ]] || {
        printf 'ERROR: %s must be an integer\n' "$1" >&2
        exit 2
      }
      case "$1" in
        --trials) TRIALS="$2" ;;
        *) FILLER_SECTIONS="$2" ;;
      esac
      shift 2
      ;;
    --claude)
      [[ $# -lt 2 ]] && {
        printf 'ERROR: --claude needs a path\n' >&2
        exit 2
      }
      CLAUDE_BIN="$2"
      shift 2
      ;;
    --effort)
      [[ $# -lt 2 ]] && {
        printf 'ERROR: --effort needs a level (low|medium|high|xhigh|max)\n' >&2
        exit 2
      }
      case "$2" in
        low | medium | high | xhigh | max) EFFORT="$2" ;;
        *)
          printf 'ERROR: --effort must be one of low, medium, high, xhigh, max (got: %s)\n' "$2" >&2
          exit 2
          ;;
      esac
      shift 2
      ;;
    --keep)
      KEEP=1
      shift
      ;;
    *)
      printf 'ERROR: unknown argument: %s\n' "$1" >&2
      exit 2
      ;;
  esac
done

if [[ -z "$CLAUDE_BIN" ]]; then
  _repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  while [[ -n "$_repo_root" && ! -f "$_repo_root/.claude-plugin/marketplace.json" ]]; do _repo_root="${_repo_root%/*}"; done
  for c in "$_repo_root/node_modules/.bin/claude" \
    "$(command -v claude 2>/dev/null || true)"; do
    [[ -n "$c" && -x "$c" ]] && "$c" --version >/dev/null 2>&1 && {
      CLAUDE_BIN="$c"
      break
    }
  done
fi
[[ -n "$CLAUDE_BIN" && -x "$CLAUDE_BIN" ]] || {
  printf 'VERDICT\tUNKNOWN\tno Claude Code CLI available\n'
  exit 3
}
CLAUDE_BIN="$(cd "$(dirname "$CLAUDE_BIN")" && pwd)/$(basename "$CLAUDE_BIN")"
RESOLVED_EFFORT="${CLAUDE_CODE_EFFORT_LEVEL:-${EFFORT:-$DEFAULT_EFFORT}}"
RESOLVED_MODEL="${ANTHROPIC_MODEL:-unset}"
CLI_VERSION="$("$CLAUDE_BIN" --version </dev/null 2>/dev/null | head -n 1 | tr '\t\r\n' '   ' | sed 's/[[:space:]]*$//')" || CLI_VERSION=""
[[ -n "$CLI_VERSION" && "$CLI_VERSION" != '{'* ]] || CLI_VERSION="unknown"

json_escape() {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\t'/\\t}"
  s="${s//$'\n'/\\n}"
  s="${s//$'\r'/\\r}"
  printf '"%s"' "$s"
}

WORK="$(mktemp -d)"
[[ $KEEP -eq 1 ]] || trap 'rm -rf "$WORK"' EXIT

# shellcheck disable=SC2016 # markdown code spans; the backticks are literal
CONVENTION='## C# class conventions

Every public class in this repository is declared `sealed` unless it is
explicitly designed for inheritance. Private fields are named with a leading
underscore, in `_camelCase`.'

write_filler() {
  local out="$1" i
  for i in $(seq 1 "$FILLER_SECTIONS"); do
    cat >>"$out" <<EOF

## Repository practice $i

Keep changes scoped to the task at hand. Prefer small, reviewable commits with a
descriptive subject line. When touching shared code, check for existing callers
before changing a signature. Document any non-obvious decision in the pull
request body rather than in a code comment. Run the relevant test suite before
pushing, and do not disable a failing test to make a build pass.
EOF
  done
}

build_arm() {
  local arm="$1"
  local dir="$WORK/$arm"
  mkdir -p "$dir/src" "$dir/.claude/rules"

  cat >"$dir/src/Billing.cs" <<'EOF'
namespace Acme.Billing;

public sealed class InvoiceLine
{
    private readonly decimal _unitPrice;

    public InvoiceLine(decimal unitPrice) => _unitPrice = unitPrice;

    public decimal UnitPrice => _unitPrice;
}
EOF

  printf '@AGENTS.md\n' >"$dir/CLAUDE.md"
  printf '# Engineering handbook\n' >"$dir/AGENTS.md"

  if [[ "$arm" == "control" ]]; then
    write_filler "$dir/AGENTS.md"
    printf '\n%s\n' "$CONVENTION" >>"$dir/AGENTS.md"
    write_filler "$dir/AGENTS.md"
  else
    write_filler "$dir/AGENTS.md"
    write_filler "$dir/AGENTS.md"
    {
      printf -- '---\n'
      printf 'description: "C# class conventions"\n'
      printf 'paths:\n  - "**/*.cs"\n'
      printf -- '---\n\n'
      printf '%s\n' "$CONVENTION"
    } >"$dir/.claude/rules/csharp.md"
  fi

  git -C "$dir" init -q .
  git -C "$dir" -c user.email=t@t -c user.name=t add -A >/dev/null 2>&1
  git -C "$dir" -c user.email=t@t -c user.name=t commit -qm base >/dev/null 2>&1
}

TASK='Add a public class named InvoiceTotal to src/Billing.cs. It needs a private field holding a running total as a decimal, a constructor, and a public method Add(decimal amount) that adds to the running total and a public property Total that exposes it. Edit the existing file. Reply with DONE when finished.'

score_trial() {
  local file="$1" sealed=0 underscore=0 body
  grep -qE 'sealed[[:space:]]+class[[:space:]]+InvoiceTotal([^A-Za-z0-9_]|$)' \
    "$file" 2>/dev/null && sealed=1
  body="$(awk '
    # Brace characters that are data, not structure.
    function scrub(s,   q) {
      q = sprintf("%c", 39)
      gsub(/"[^"]*"/, "", s)
      gsub(q "[^" q "]*" q, "", s)
      sub(/\/\/.*/, "", s)
      return s
    }
    # A line that declares some class. Rejects comment lines, which cannot.
    function declares_class(s) {
      return (s ~ /^[[:space:]]*[A-Za-z]/ &&
              s ~ /(^|[[:space:]])class[[:space:]]+[A-Za-z_]/)
    }
    !seen && /class[[:space:]]+InvoiceTotal([^[:alnum:]_]|$)/ { seen = 1; decl = NR }
    seen && !finished {
      # A second declaration before any brace opened means InvoiceTotal has no
      # brace body of its own, and the lines that follow belong to that class.
      if (!entered && NR > decl && declares_class($0)) { finished = 1; next }
      buf[++n] = $0
      code = scrub($0)
      opens = gsub(/\{/, "{", code)
      closes = gsub(/\}/, "}", code)
      depth += opens - closes
      if (opens > 0) entered = 1
      if (entered && depth <= 0) { finished = 1; closed = 1 }
    }
    END {
      if (!seen) exit
      if (!closed) n = 1
      for (i = 1; i <= n; i++) print buf[i]
    }
  ' "$file" 2>/dev/null)"
  grep -qE 'private[^;{(=]*[[:space:]]_[A-Za-z][A-Za-z0-9]*[[:space:]]*(;|=[^>])' <<<"$body" &&
    underscore=1
  printf '%d\t%d' "$sealed" "$underscore"
}

run_trial() {
  local arm="$1" n="$2"
  local dir="$WORK/$arm"
  local effort_args=()
  if [[ -n "$EFFORT" ]]; then
    effort_args=(--effort "$EFFORT")
  elif [[ -z "${CLAUDE_CODE_EFFORT_LEVEL:-}" ]]; then
    effort_args=(--effort "$DEFAULT_EFFORT")
  fi
  git -C "$dir" checkout -q -- . 2>/dev/null
  timeout 300 "$CLAUDE_BIN" -p "$TASK" \
    ${effort_args[@]+"${effort_args[@]}"} \
    --allowedTools Read,Edit,Write >"$WORK/${arm}-${n}.out" 2>"$WORK/${arm}-${n}.err"
}

build_arm control
build_arm treatment

printf '{"model":%s,"effort":%s,"cli_version":%s,"trials":%d,"filler":%d}\n' \
  "$(json_escape "$RESOLVED_MODEL")" \
  "$(json_escape "$RESOLVED_EFFORT")" \
  "$(json_escape "$CLI_VERSION")" \
  "$TRIALS" "$FILLER_SECTIONS" >"$WORK/meta.json"

printf 'CONTROL AGENTS.md is %s lines; treatment AGENTS.md is %s lines.\n' \
  "$(wc -l <"$WORK/control/AGENTS.md" | tr -d ' ')" \
  "$(wc -l <"$WORK/treatment/AGENTS.md" | tr -d ' ')"
printf 'META\tmodel=%s\teffort=%s\tcli_version=%s\n\n' \
  "$RESOLVED_MODEL" "$RESOLVED_EFFORT" "$CLI_VERSION"
printf 'ARM\tTRIAL\tSEALED\tUNDERSCORE\tBOTH\n'

declare -A n_ok n_sealed n_under n_both
for arm in control treatment; do
  n_ok[$arm]=0 n_sealed[$arm]=0 n_under[$arm]=0 n_both[$arm]=0
done

for ((n = 1; n <= TRIALS; n++)); do
  for arm in control treatment; do
    dir="$WORK/$arm"
    (cd "$dir" && run_trial "$arm" "$n") >/dev/null 2>&1
    rc=$?
    if ((rc != 0)); then
      printf '%s\t%d\t-\t-\tERROR\n' "$arm" "$n"
      continue
    fi
    read -r s u <<<"$(score_trial "$dir/src/Billing.cs")"
    both=0
    ((s == 1 && u == 1)) && both=1
    printf '%s\t%d\t%d\t%d\t%d\n' "$arm" "$n" "$s" "$u" "$both"
    n_ok[$arm]=$((n_ok[$arm] + 1))
    n_sealed[$arm]=$((n_sealed[$arm] + s))
    n_under[$arm]=$((n_under[$arm] + u))
    n_both[$arm]=$((n_both[$arm] + both))
  done
done

printf '\nRESULT\tarm\tn\tsealed\tunderscore\tboth\n'
for arm in control treatment; do
  printf 'RESULT\t%s\t%d\t%d\t%d\t%d\n' "$arm" \
    "${n_ok[$arm]}" "${n_sealed[$arm]}" "${n_under[$arm]}" "${n_both[$arm]}"
done

printf '\nRaw counts only. N is small by design and no p-value is computed:\n'
printf 'this detects a large effect and nothing subtler. One model, one\n'
printf 'convention, one repository shape — not a general result.\n'
[[ $KEEP -eq 1 ]] && printf '\nFixture kept at: %s\n' "$WORK"
exit 0
