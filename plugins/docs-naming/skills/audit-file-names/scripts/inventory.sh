#!/usr/bin/env bash
# Every single-quoted `${...}` below is a jq program argument, never a shell expansion.
# shellcheck disable=SC2016
# Exit: 0 the inventory ran (offenders are findings, not failures),
#       2 usage, a missing prerequisite, an unreadable configuration, or an
#         unimplemented rule.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RESOLVER="$SCRIPT_DIR/../../../scripts/resolve-config.sh"
ROOT_SCOPES="$SCRIPT_DIR/../../../scripts/root-scopes.jq"
# shellcheck source=../../../lib/load-config.sh
. "$SCRIPT_DIR/../../../lib/load-config.sh"

die() {
  printf 'inventory: %s\n' "$1" >&2
  exit "${2:-2}"
}

usage() {
  cat <<'EOF'
List the file names in a tree that break the configured rule.
Usage: inventory.sh [--config <json>] [--root <dir> | --repo <dir>] [--json] [--unattended]
  --config <json>  a resolved configuration document (default: resolve-config.sh for the root)
  --root <dir>     repository to inventory (default: git toplevel of the working directory)
  --repo <dir>     the same as --root
  --json           print one candidate-handoff/v1 envelope instead of the TSV rows
  --unattended     strictly read-only, never prompts
Exit: 0 the inventory ran (offenders are findings, not failures); 2 usage, a missing prerequisite,
an unreadable configuration, or an unimplemented rule. With --json, everything but a usage error
is a gaps[] entry in an envelope that exits 0.
EOF
}

CONFIG_FILE=""
ROOT=""
JSON=0
HANDOFF_SCRIPT="skills/audit-file-names/scripts/inventory.sh"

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

elapsed_ms() {
  local e=$(($(now_ms) - START_MS))
  ((e >= 0)) || e=0
  printf '%s' "$e"
}

json_escape() {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\t'/\\t}"
  s="${s//$'\n'/\\n}"
  s="${s//$'\r'/}"
  printf '%s' "$s"
}

repo_identity() {
  local url
  url="$(git -C "$1" remote get-url origin 2>/dev/null | tr -d '\r')"
  url="${url%.git}"
  if [[ "$url" =~ ^(https?|ssh)://[^/]+/(.+)$ ]]; then
    printf '%s\n' "${BASH_REMATCH[2]}"
  elif [[ "$url" =~ ^[^@/]+@[^:]+:(.+)$ ]]; then
    printf '%s\n' "${BASH_REMATCH[1]}"
  elif [[ -n "$url" ]]; then
    printf '%s\n' "$url"
  else
    (cd "$1" && pwd -P)
  fi
}

# A check that cannot run: a gap envelope under --json, else the usual exit 2.
gap_or_die() {
  [[ "$JSON" -eq 1 ]] || die "$3"
  printf '{"schema_version":"candidate-handoff/v1","producer":{"plugin":"docs-naming","skill":"audit-file-names","script":"%s"},"repo":"%s","status":"gap","elapsed_ms":%s,"candidates":[],"gaps":[{"code":"%s","surface":"%s","detail":"%s"}]}\n' \
    "$HANDOFF_SCRIPT" "$(json_escape "${GAP_REPO:-$(pwd -P)}")" "$(elapsed_ms)" "$1" "$(json_escape "$2")" "$(json_escape "$3")"
  exit 0
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --config)
      shift
      [[ $# -gt 0 ]] || die "--config needs a file"
      CONFIG_FILE="$1"
      ;;
    --root | --repo)
      [[ $# -gt 1 ]] || die "$1 needs a directory"
      shift
      ROOT="$1"
      ;;
    --json) JSON=1 ;;
    --unattended) export GIT_OPTIONAL_LOCKS=0 GIT_TERMINAL_PROMPT=0 ;;
    --user-config)
      shift
      [[ $# -gt 0 ]] || die "--user-config needs a value"
      export CLAUDE_PLUGIN_OPTION_FILE_NAMES="$1"
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      die "unknown argument '$1'"
      ;;
  esac
  shift
done

[[ -z "$ROOT" || -d "$ROOT" ]] || die "--root '$ROOT' is not a directory"
GAP_REPO="$(cd "${ROOT:-.}" && pwd -P)"
command -v git >/dev/null 2>&1 || gap_or_die tool-missing git "git is required and is not on PATH"
command -v jq >/dev/null 2>&1 || gap_or_die tool-missing jq "jq is required and is not on PATH"
if [[ "$JSON" -eq 1 ]] && ! git -C "${ROOT:-.}" rev-parse --git-dir >/dev/null 2>&1; then
  gap_or_die not-a-repository git "$GAP_REPO is not inside a git repository, so no tracked file can be listed"
fi

resolve_git_root
GAP_REPO="$(repo_identity "$ROOT")"
if [[ "$JSON" -eq 1 ]]; then
  CONFIG="$(load_config 2>/dev/null && printf '%s' "$CONFIG")" ||
    gap_or_die config-unreadable file_names "the docs-naming configuration could not be resolved or read"
else
  load_config
fi

RULE="$(cfg '.file_names.rule')"
REGEX="$(cfg '.file_names.regex')"
[[ "$RULE" == "lower-kebab" ]] ||
  gap_or_die rule-unimplemented file_names.rule "rule '$RULE' is not implemented by this version (known: lower-kebab)"
[[ -n "$REGEX" ]] || gap_or_die config-unreadable file_names.regex "the configuration carries no regex"

SCOPES="$(printf '%s' "$CONFIG" | jq -c -f "$ROOT_SCOPES" 2>/dev/null | tr -d '\r')" ||
  gap_or_die config-unreadable file_names.roots "the configuration's roots are not strings or {path, extensions, exempt_paths} objects"
n_scopes="$(printf '%s' "$SCOPES" | jq 'length')"
[[ "${n_scopes:-0}" -gt 0 ]] || gap_or_die config-unreadable file_names.roots "the configuration declares no roots"
unsafe="$(printf '%s' "$SCOPES" | jq -r '[.[].unsafe | values][0] // empty' | tr -d '\r')"
[[ -z "$unsafe" ]] || gap_or_die config-unreadable file_names.roots "a root's path or exempt_paths entry $unsafe"

roots_pathspec=()
while IFS= read -r r; do
  [[ -n "$r" ]] && roots_pathspec+=("$r")
done < <(printf '%s' "$SCOPES" | jq -r '.[].specs[]' | tr -d '\r')

exempt_paths_pathspec=()
while IFS= read -r p; do
  [[ -n "$p" ]] || continue
  exempt_paths_pathspec+=(":(glob)$p")
done < <(cfg '.file_names.exempt_paths[]')

ALL_PATHS="$(git -C "$ROOT" ls-files -- "${roots_pathspec[@]}")" ||
  die "git ls-files refused the roots' pathspecs"
if [[ "${#exempt_paths_pathspec[@]}" -gt 0 ]]; then
  EXEMPT_BY_PATH="$(git -C "$ROOT" ls-files -- "${exempt_paths_pathspec[@]}")" ||
    die "git ls-files refused file_names.exempt_paths"
else
  EXEMPT_BY_PATH=""
fi

JUDGED=""
s=0
while [[ "$s" -lt "$n_scopes" ]]; do
  spec=()
  while IFS= read -r one; do
    [[ -n "$one" ]] && spec+=("$one")
  done < <(printf '%s' "$SCOPES" | jq -r --argjson s "$s" '.[$s].specs[]' | tr -d '\r')
  exspec=()
  while IFS= read -r one; do
    [[ -n "$one" ]] && exspec+=(":(glob)$one")
  done < <(printf '%s' "$SCOPES" | jq -r --argjson s "$s" '.[$s].exempt[]' | tr -d '\r')
  claimed="$(git -C "$ROOT" ls-files -- "${spec[@]}" | LC_ALL=C sort -u)"
  if [[ "${#exspec[@]}" -gt 0 ]]; then
    claimed="$(LC_ALL=C comm -23 <(printf '%s\n' "$claimed") \
      <(git -C "$ROOT" ls-files -- "${exspec[@]}" | LC_ALL=C sort -u))"
  fi
  JUDGED="$JUDGED$claimed
"
  s=$((s + 1))
done
EXEMPT_BY_ROOT="$(LC_ALL=C comm -23 <(printf '%s\n' "$ALL_PATHS" | LC_ALL=C sort -u) \
  <(printf '%s' "$JUDGED" | LC_ALL=C sort -u) | sed '/^$/d')"

TRACKED="$(git -C "$ROOT" ls-files)"

# One pass over tagged streams: P exempt_paths, R root exempt_paths, T every tracked path,
# A each path to judge. Hash sets keep it linear in the path count.
rows="$(
  {
    printf '%s\n' "$EXEMPT_BY_PATH" | awk 'length {print "P\t" $0}'
    printf '%s\n' "$EXEMPT_BY_ROOT" | awk 'length {print "R\t" $0}'
    printf '%s\n' "$TRACKED" | awk 'length {print "T\t" $0}'
    printf '%s\n' "$ALL_PATHS" | awk 'length {print "A\t" $0}'
  } | INV_REGEX="$REGEX" \
    INV_BASENAMES="$(cfg '.file_names.exempt_basenames[]')" \
    INV_EXTENSIONS="$(cfg '.file_names.exempt_extensions[]')" \
    LC_ALL=C awk '
      BEGIN {
        re = ENVIRON["INV_REGEX"]
        n = split(ENVIRON["INV_BASENAMES"], a, "\n"); for (i = 1; i <= n; i++) if (a[i] != "") bases[a[i]] = 1
        n = split(ENVIRON["INV_EXTENSIONS"], a, "\n"); for (i = 1; i <= n; i++) if (a[i] != "") exts[a[i]] = 1
      }
      function propose(b) {
        b = tolower(b)
        gsub(/[_ ]/, "-", b)
        gsub(/-+/, "-", b)
        sub(/^-/, "", b)
        if (match(b, /-\.[^.]*$/)) b = substr(b, 1, RSTART - 1) substr(b, RSTART + 1)
        sub(/-$/, "", b)
        return b
      }
      {
        tag = substr($0, 1, 1)
        path = substr($0, 3)
      }
      tag == "P" { by_path[path] = 1; next }
      tag == "R" { by_root[path] = 1; next }
      tag == "T" {
        low = tolower(path)
        if (!(low in first)) first[low] = path
        else if (!(low in second)) second[low] = path
        if (index(path, "/")) top[tolower(substr(path, 1, index(path, "/") - 1))] = 1
        next
      }
      {
        scanned++
        base = path; sub(/.*\//, "", base)
        ext = ""
        if (index(base, ".")) { ext = base; sub(/.*\./, "", ext) }
        if (path in by_path) { print "EXEMPT\t" path "\texempt_paths"; next }
        if (path in by_root) { print "EXEMPT\t" path "\troot exempt_paths"; next }
        if (base in bases) { print "EXEMPT\t" path "\texempt_basenames"; next }
        if (ext != "" && (ext in exts)) { print "EXEMPT\t" path "\texempt_extensions"; next }
        if (base ~ re) next
        pb = propose(base)
        if (pb == "" || pb == base) { print "EXEMPT\t" path "\tno-legal-proposal"; next }
        proposed = pb
        if (index(path, "/")) { proposed = path; sub(/[^\/]*$/, "", proposed); proposed = proposed pb }
        old[++n_off] = path
        new[n_off] = proposed
      }
      END {
        for (i = 1; i <= n_off; i++) {
          f = tolower(new[i])
          twin = ""
          if (f in first) twin = (first[f] != old[i]) ? first[f] : ((f in second) ? second[f] : "")
          if (twin != "") print "COLLISION\t" new[i] "\t" twin
          else if (f in top) print "COLLISION\t" new[i] "\ta directory already folds to this path"
        }
        for (i = 1; i <= n_off; i++) print "PAIR\t" old[i] "\t" new[i]
        print "COUNT\t" scanned + 0
      }'
)"
scanned="$(printf '%s\n' "$rows" | awk -F'\t' '$1 == "COUNT" {print $2}')"
offenders="$(printf '%s\n' "$rows" | awk -F'\t' '$1 == "PAIR" {print $2 "\t" $3}')"

dupes="$(printf '%s\n' "$offenders" | awk -F'\t' 'NF==2 {print tolower($2)}' | sort | uniq -d)"
report="$(
  printf '%s\n' "$rows" | awk -F'\t' '$1 == "EXEMPT" || $1 == "COLLISION"'
  while IFS= read -r d; do
    [[ -n "$d" ]] || continue
    printf 'COLLISION\t%s\ttwo offenders propose this same name\n' "$d"
  done <<<"$dupes"
)"
if ! grep -q '^COLLISION' <<<"$report"; then
  report="$report
$(printf '%s\n' "$offenders" | awk -F'\t' 'NF==2 {print "OFFENDER\t" $1 "\t" $2}')"
fi
report="$(sed '/^$/d' <<<"$report")"

roots_joined="$(printf '%s' "$SCOPES" | jq -r 'map(.label) | join(",")' | tr -d '\r')"
if [[ "$scanned" -eq 0 ]]; then
  printf 'inventory: no tracked files under the configured roots (%s); this is an empty root, not a clean tree\n' "$roots_joined" >&2
fi

if [[ "$JSON" -eq 0 ]]; then
  [[ -z "$report" ]] || printf '%s\n' "$report"
  printf 'SCANNED\t%d\t%s\n' "$scanned" "$roots_joined"
  exit 0
fi

printf '%s\n' "$report" | jq -R -s -c \
  --arg script "$HANDOFF_SCRIPT" --arg repo "$GAP_REPO" --arg regex "$REGEX" \
  --arg roots "$roots_joined" --argjson scanned "$scanned" --argjson start "$START_MS" \
  --argjson now "$(now_ms)" '
  def loc: if test("^[^/]") and (test("(^|/)\\.\\.(/|$)|\\\\|^[A-Za-z]:") | not) then . else "." end;
  def reasons: ["a directory already folds to this path", "two offenders propose this same name"];
  [split("\n")[] | select(length > 0) | split("\t")] as $rows
  | [$rows[] | select(.[0] == "OFFENDER") | {
      id: "file-name-rule:\(.[1])",
      dimension: "file-name-rule",
      summary: "\(.[1]) breaks the lower-kebab file-name rule",
      locations: [{path: (.[1] | loc)}],
      evidence: "its basename does not match \($regex); the lower-kebab proposal is \(.[2])",
      rung: 3,
      confidence: "medium-low",
      metrics: {path: .[1], proposed: .[2], scanned: $scanned},
      size_hint: "S",
      human_gated: false
    }] as $offenders
  | [$rows[] | select(.[0] == "COLLISION") | (.[2] as $why | (reasons | index([$why])) as $is_reason | {
      id: "file-name-collision:\(.[1])",
      dimension: "file-name-collision",
      summary: "renaming would fold two paths onto \(.[1]), which differ only by case",
      locations: ([{path: (.[1] | loc)}] + (if $is_reason then [] else [{path: ($why | loc)}] end)),
      evidence: (if $is_reason then $why else "\($why) already exists and differs from \(.[1]) only by case" end),
      rung: 3,
      confidence: "medium-low",
      metrics: {proposed: .[1], scanned: $scanned},
      size_hint: "S",
      human_gated: true
    })] as $collisions
  | (if $scanned == 0 then [{code: "root-empty", surface: "file_names.roots",
      detail: "no tracked files under the configured roots (\($roots)); this is an empty root, not a clean tree"}] else [] end) as $gaps
  | {
      schema_version: "candidate-handoff/v1",
      producer: {plugin: "docs-naming", skill: "audit-file-names", script: $script},
      repo: $repo,
      status: (if ($gaps | length) == 0 then "ok" elif $scanned == 0 then "gap" else "partial" end),
      elapsed_ms: ([$now - $start, 0] | max),
      candidates: ($collisions + $offenders),
      gaps: $gaps
    }'
