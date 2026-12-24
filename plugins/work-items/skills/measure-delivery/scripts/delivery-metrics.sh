#!/usr/bin/env bash
# Exit codes:
#   0   report written (or candidate-handoff/v1 envelope written, including partial/gap)
#   2   usage: a missing, repeated or unknown argument, or a malformed value
#   3   a git read failed (without --json/--handoff-json)
#   8   prerequisite missing: git or jq is not on PATH (without --json/--handoff-json)

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

now_ms() {
  local ms
  ms="$(date +%s%3N 2>/dev/null)"
  if [[ "$ms" =~ ^[0-9]+$ ]]; then
    printf '%s\n' "$ms"
  else
    printf '%s000\n' "$(date +%s)"
  fi
}

START_MS="$(now_ms)"

err() { printf 'delivery-metrics: %s\n' "$*" >&2; }
usage() {
  cat <<'TXT'
The five DORA delivery metrics for one repository's default branch, as a team trend, from git history alone.

Usage: delivery-metrics.sh [--repo <dir>] [--branch <ref>] [--since <YYYY-MM-DD>] [--until <YYYY-MM-DD>] [--bucket week|month] [--deploy-signal merge-to-default-branch] [--json|--handoff-json] [--unattended]
  --repo           repository directory (default: the current directory)
  --branch         the default branch ref (default: what origin/HEAD names)
  --since          first UTC day of the window (default: the 84 days ending with --until)
  --until          last UTC day of the window, inclusive (default: now)
  --bucket         trend period: week (ISO weeks, Monday start) or month
  --deploy-signal  what counts as a deployment; only merge-to-default-branch
  --json           print a candidate-handoff/v1 envelope to stdout (alias: --handoff-json)
  --unattended     strictly read-only with no prompts; missing prerequisites become gaps[] under --json

Exit 0 report/envelope written; 2 usage; 3 a git read failed; 8 git or jq not on PATH.
TXT
}

REPO="." BRANCH="" SINCE="" UNTIL="" BUCKET="" SIGNAL="" SEEN=" "
HANDOFF_JSON=0 UNATTENDED=0
while (($#)); do
  case "$1" in
    --repo | --branch | --since | --until | --bucket | --deploy-signal)
      (($# >= 2)) || {
        err "$1 requires a value"
        exit 2
      }
      [[ "$SEEN" != *" $1 "* ]] || {
        err "$1 given twice"
        exit 2
      }
      SEEN+="$1 "
      case "$1" in
        --repo) REPO="$2" ;;
        --branch) BRANCH="$2" ;;
        --since) SINCE="$2" ;;
        --until) UNTIL="$2" ;;
        --bucket) BUCKET="$2" ;;
        --deploy-signal) SIGNAL="$2" ;;
        *) ;;
      esac
      shift 2
      ;;
    --json | --handoff-json)
      [[ "$SEEN" != *" --json "* ]] || {
        err "$1 given twice"
        exit 2
      }
      SEEN+="--json "
      HANDOFF_JSON=1
      shift
      ;;
    --unattended)
      [[ "$SEEN" != *" --unattended "* ]] || {
        err "--unattended given twice"
        exit 2
      }
      SEEN+="--unattended "
      UNATTENDED=1
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      err "unknown argument: $1"
      exit 2
      ;;
  esac
done

SIGNAL="${SIGNAL:-merge-to-default-branch}"
[[ "$SIGNAL" == merge-to-default-branch ]] || {
  err "--deploy-signal must be merge-to-default-branch"
  exit 2
}
BUCKET="${BUCKET:-week}"
[[ "$BUCKET" == week || "$BUCKET" == month ]] || {
  err "--bucket must be week or month"
  exit 2
}
[[ -d "$REPO" ]] || {
  err "--repo is not a directory: $REPO"
  exit 2
}

elapsed_ms() {
  local end diff
  end="$(now_ms)"
  diff=$((end - START_MS))
  ((diff < 0)) && diff=0
  printf '%s\n' "$diff"
}

json_escape() {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\n'/\\n}"
  s="${s//$'\r'/}"
  printf '%s' "$s"
}

repo_identity() {
  local abs url=""
  abs="$(cd "$REPO" && pwd -P)"
  if command -v git >/dev/null 2>&1; then
    url="$(git -C "$REPO" remote get-url origin 2>/dev/null || true)"
  fi
  if [[ -n "$url" ]]; then
    url="${url%.git}"
    if [[ "$url" =~ ^(https?|ssh)://[^/]+/(.+)$ ]]; then
      url="${BASH_REMATCH[2]}"
    elif [[ "$url" =~ ^[^@]+@[^:]+:(.+)$ ]]; then
      url="${BASH_REMATCH[1]}"
    fi
    printf '%s\n' "$url"
    return 0
  fi
  printf '%s\n' "$abs"
}

emit_gap() {
  local code="$1" surface="$2" detail="$3" repo_id ms
  repo_id="$(repo_identity)"
  ms="$(elapsed_ms)"
  if command -v jq >/dev/null 2>&1; then
    jq -n \
      --arg repo "$repo_id" \
      --argjson elapsed "$ms" \
      --arg code "$code" \
      --arg surface "$surface" \
      --arg detail "$detail" '{
        schema_version: "candidate-handoff/v1",
        producer: {
          plugin: "work-items",
          skill: "measure-delivery",
          script: "skills/measure-delivery/scripts/delivery-metrics.sh"
        },
        repo: $repo,
        status: "gap",
        elapsed_ms: $elapsed,
        candidates: [],
        gaps: [{code: $code, surface: $surface, detail: $detail}]
      }'
  else
    printf '{"schema_version":"candidate-handoff/v1","producer":{"plugin":"work-items","skill":"measure-delivery","script":"skills/measure-delivery/scripts/delivery-metrics.sh"},"repo":"%s","status":"gap","elapsed_ms":%s,"candidates":[],"gaps":[{"code":"%s","surface":"%s","detail":"%s"}]}\n' \
      "$(json_escape "$repo_id")" "$ms" "$(json_escape "$code")" "$(json_escape "$surface")" "$(json_escape "$detail")"
  fi
  exit 0
}

read_failed() {
  ((HANDOFF_JSON)) && emit_gap "$1" "$2" "$3"
  err "$3"
  exit 3
}

for tool in git jq; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    if ((HANDOFF_JSON)); then
      emit_gap "tool-missing" "$tool" "$tool is not on PATH, so delivery metrics could not be read"
    fi
    err "$tool is not on PATH"
    exit 8
  fi
done

day_epoch() {
  [[ "$1" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || return 1
  jq -n --arg d "$1" '$d + "T00:00:00Z" | fromdateiso8601 | if todate[0:10] == $d then . else error end' 2>/dev/null
}
if [[ -n "$UNTIL" ]]; then
  until_start="$(day_epoch "$UNTIL")" || {
    err "--until must be a YYYY-MM-DD date"
    exit 2
  }
  UNTIL_EPOCH=$((until_start + 86400))
else
  UNTIL_EPOCH="$(date +%s)"
fi
if [[ -n "$SINCE" ]]; then
  SINCE_EPOCH="$(day_epoch "$SINCE")" || {
    err "--since must be a YYYY-MM-DD date"
    exit 2
  }
else
  SINCE_EPOCH=$(((UNTIL_EPOCH - 84 * 86400) / 86400 * 86400))
fi
((SINCE_EPOCH < UNTIL_EPOCH)) || {
  err "--since must come before --until"
  exit 2
}

if ! git -C "$REPO" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  if ((HANDOFF_JSON)); then
    emit_gap "not-a-repository" "git" "$REPO is not inside a git work tree"
  fi
  err "--repo is not inside a git work tree: $REPO"
  exit 2
fi

if [[ -z "$BRANCH" ]]; then
  if ! BRANCH="$(git -C "$REPO" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)"; then
    if ((HANDOFF_JSON)); then
      emit_gap "default-branch-unresolved" "git origin/HEAD" "origin/HEAD names no default branch and no --branch was passed"
    fi
    err "origin/HEAD names no default branch; pass --branch"
    exit 2
  fi
fi
[[ "$BRANCH" =~ ^[A-Za-z0-9._/-]+$ && "$BRANCH" != -* ]] || {
  err "--branch is not a usable ref name: $BRANCH"
  exit 2
}
if ! git -C "$REPO" rev-parse --verify --quiet "$BRANCH^{commit}" >/dev/null; then
  if ((HANDOFF_JSON && UNATTENDED)); then
    emit_gap "branch-unresolved" "git ref" "--branch $BRANCH does not resolve to a commit"
  fi
  err "--branch does not resolve to a commit: $BRANCH"
  exit 2
fi

TMP="$(mktemp -d)" || read_failed "temp-dir-failed" "filesystem" "could not create temporary directory"
trap 'rm -rf "$TMP"' EXIT

repo_log() { git -C "$REPO" log --no-show-signature "$@"; }

if ! repo_log -z --first-parent --format='%H%x1f%at%x1f%ct%x1f%s' \
  "$BRANCH" -- >"$TMP/deploys"; then
  read_failed "git-read-failed" "git log" "git log failed on $BRANCH"
fi

if ! repo_log -z --first-parent --fixed-strings --regexp-ignore-case --grep='reverts' \
  --format='%H%x1f%ct%x1f%b' "$BRANCH" -- >"$TMP/bodies"; then
  read_failed "git-read-failed" "git log" "git log failed reading revert bodies on $BRANCH"
fi

if ! repo_log --first-parent --merges --format='%H %ct %P' "$BRANCH" -- >"$TMP/merges"; then
  read_failed "git-read-failed" "git log" "git log failed listing the merges on $BRANCH"
fi
: >"$TMP/members"
while read -r sha ct first rest; do
  ((ct >= SINCE_EPOCH)) || continue
  read -r -a others <<<"$rest"
  if ! repo_log -z --format="$sha%x1f%H%x1f%at%x1f%B" "${others[@]}" "^$first" -- >>"$TMP/members"; then
    read_failed "git-read-failed" "git log" "git log failed for the commits merged by $sha"
  fi
done <"$TMP/merges"

if ! jq -rn --rawfile bodies "$TMP/bodies" --rawfile members "$TMP/members" \
  --argjson since "$SINCE_EPOCH" '
  def records: split("\u0000") | map(select(length > 0) | split("\u001f"));
  (($bodies | records | map(select((.[1] | tonumber) >= $since) | [.[0], (.[2] // "")]))
   + ($members | records | map([.[0], (.[3] // "")])))[]
  | .[0] as $d | .[1] | scan("This reverts (?:commit )?([0-9a-f]{40})") | "\($d)\t\(.[0])"
' >"$TMP/named"; then
  read_failed "revert-parse-failed" "jq" "could not read the revert lines"
fi
: >"$TMP/reachable"
while IFS=$'\t' read -r deploy named; do
  if git -C "$REPO" merge-base --is-ancestor "$named" "$deploy^1" 2>/dev/null; then
    printf '%s\t%s\n' "$deploy" "$named" >>"$TMP/reachable"
  fi
done < <(sort -u "$TMP/named")

IS_SHALLOW="$(git -C "$REPO" rev-parse --is-shallow-repository 2>/dev/null || echo false)"
REPO_ID="$(repo_identity)"
ELAPSED_NOW="$(elapsed_ms)"

jq -n \
  --rawfile raw "$TMP/deploys" \
  --rawfile bodies "$TMP/bodies" \
  --rawfile members "$TMP/members" \
  --rawfile reachable "$TMP/reachable" \
  --argjson since "$SINCE_EPOCH" \
  --argjson until "$UNTIL_EPOCH" \
  --arg bucket "$BUCKET" \
  --arg branch "$BRANCH" \
  --arg signal "$SIGNAL" \
  --argjson handoff "$HANDOFF_JSON" \
  --arg repo_id "$REPO_ID" \
  --arg shallow "$IS_SHALLOW" \
  --argjson elapsed_ms "$ELAPSED_NOW" -f "$SCRIPT_DIR/delivery-metrics.jq" || {
  read_failed "compute-failed" "jq" "could not compute the report"
}
