#!/usr/bin/env bash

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

# shellcheck source=./lib/discover.sh
. "$SCRIPT_DIR/lib/discover.sh"

usage() {
  cat <<'EOF'
detect.sh — deterministic fact emitter for instruction-placement's audit.

Usage:
  detect.sh [--root <dir>] [--tier core|expanded] [--json] [--unattended]
            [--] [<path>...]
  detect.sh identity [--root <dir>] --file <path> --start <n>
                     --direction demote|promote --destination <rung>

  --root <dir>       repository root (default: cwd)
  --repo <dir>       the same as --root
  --tier core        instruction surfaces only; skip ordinary documentation
  --tier expanded    instruction surfaces plus tracked documentation (default)
  <path>...          emit facts for exactly these files, ignoring tier
  --json             print one candidate-handoff/v1 envelope instead of the TSV
  --unattended       strictly read-only, never prompts

Records (TSV, sorted, deterministic):
  FILE     path  tier  total_lines
  SECTION  path  start  end  level  heading
  SIGNAL   path  start  normative_hits  markers
  HINT     path  start  kind  value          kind: ext | dir | lang
  RULE     path  scope  globs                scope: scoped | unscoped
  SKIP     path  reason
  SUMMARY  files_swept  files_skipped  sections  rules
  IDENTITY path  start  check  claim  anchor/v1  finding_id  heading_path
                                                 (identity subcommand only)

identity rungs: path-scoped-rule, nested-agents-md, skill, linter, deletion.

Facts only — this script classifies nothing and proposes nothing. --json maps
the facts to candidates by fixed rules (docs/contracts/candidate-handoff/
adopters/instruction-placement.md); a check it cannot run becomes a gaps[]
entry and the envelope still exits 0.

Exit: 0 success; 2 usage error.
EOF
}

die() {
  printf 'ERROR: %s\n' "$1" >&2
  exit 2
}

ROOT="$PWD"
TIER="expanded"
JSON=0
declare -a EXPLICIT=()
IDENTITY=0
ID_FILE="" ID_START="" ID_DIRECTION="" ID_RUNG=""

id_die() {
  printf 'ERROR: %s\n' "$1" >&2
  usage >&2
  exit 2
}

if [[ "${1:-}" == "identity" ]]; then
  IDENTITY=1
  shift
  while [[ $# -gt 0 ]]; do
    [[ $# -lt 2 ]] && id_die "$1 needs a value"
    case "$1" in
      --root | --repo) ROOT="$2" ;;
      --file) ID_FILE="$2" ;;
      --start) ID_START="$2" ;;
      --direction) ID_DIRECTION="$2" ;;
      --destination) ID_RUNG="$2" ;;
      *) id_die "unknown argument: $1" ;;
    esac
    shift 2
  done
  [[ -n "$ID_FILE" ]] || id_die "--file is required"
  [[ "$ID_FILE" != /* ]] || id_die "--file must be a path relative to --root: $ID_FILE"
  [[ "$ID_START" =~ ^[0-9]+$ ]] || id_die "--start must be an integer"
  case "$ID_DIRECTION" in
    demote | promote) ;;
    *) id_die "--direction must be demote or promote" ;;
  esac
  case "$ID_RUNG" in
    path-scoped-rule | nested-agents-md | skill | linter | deletion) ;;
    *) id_die "--destination must be path-scoped-rule, nested-agents-md, skill, linter, or deletion" ;;
  esac
  case "/$ID_FILE/" in
    */./* | */../* | *//* | *\\*) id_die "--file must be a canonical relative path (no ., .., empty or backslash segments): $ID_FILE" ;;
    *) ;;
  esac
  command -v sha256sum >/dev/null 2>&1 || command -v shasum >/dev/null 2>&1 ||
    id_die "identity needs sha256sum or shasum"
  EXPLICIT=("$ID_FILE")
fi

while [[ $IDENTITY -eq 0 && $# -gt 0 ]]; do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    --root | --repo)
      [[ $# -lt 2 ]] && die "$1 needs a path"
      ROOT="$2"
      shift 2
      ;;
    --json)
      JSON=1
      shift
      ;;
    --unattended)
      export GIT_OPTIONAL_LOCKS=0 GIT_TERMINAL_PROMPT=0
      shift
      ;;
    --tier)
      [[ $# -lt 2 ]] && die "--tier needs core or expanded"
      case "$2" in
        core | expanded) TIER="$2" ;;
        *) die "--tier must be core or expanded" ;;
      esac
      shift 2
      ;;
    --)
      shift
      EXPLICIT+=("$@")
      break
      ;;
    -*) die "unknown argument: $1" ;;
    *)
      EXPLICIT+=("$1")
      shift
      ;;
  esac
done

[[ -d "$ROOT" ]] || die "--root is not a directory: $ROOT"
cd "$ROOT" || die "cannot enter --root: $ROOT"

is_excluded() {
  case "$1" in
    */evals/fixtures/* | evals/fixtures/* | \
      */node_modules/* | node_modules/* | \
      */vendor/* | vendor/* | \
      .git/* | \
      CHANGELOG.md | */CHANGELOG.md) return 0 ;;
    *) return 1 ;;
  esac
}

# Sets TIER_OF rather than printing it, so a caller pays no subshell per file.
classify_tier() {
  case "$1" in
    CLAUDE.md | AGENTS.md | CLAUDE.local.md | .claude/CLAUDE.md | \
      */CLAUDE.md | */AGENTS.md | */CLAUDE.local.md | \
      .claude/rules/*.md | */.claude/rules/*.md) TIER_OF=core ;;
    CONTRIBUTING.md | SECURITY.md | ARCHITECTURE.md | CONVENTIONS.md | \
      *guidelines*.md | *Guidelines*.md | \
      *conventions*.md | *Conventions*.md | \
      *standards*.md | *Standards*.md | \
      *style*.md | *Style*.md) TIER_OF=named ;;
    docs/*.md | documentation/*.md | .github/*.md) TIER_OF=docs ;;
    */README.md) TIER_OF=module-readme ;;
    *) TIER_OF=other ;;
  esac
}

declare -a FILES=()
SKIPPED=0
SKIP_ROWS="$(mktemp)"
ROWS="$(mktemp)"
GAPS="$(mktemp)"
WC_COUNTS="$(mktemp)"
trap 'rm -f "$SKIP_ROWS" "$ROWS" "$GAPS" "$WC_COUNTS"' EXIT

skip_row() {
  printf 'SKIP\t%s\t%s\n' "$1" "$2" >>"$SKIP_ROWS"
  SKIPPED=$((SKIPPED + 1))
}

gap_row() {
  printf '%s\t%s\t%s\n' "$1" "$2" "$3" >>"$GAPS"
}

if ((${#EXPLICIT[@]} > 0)); then
  for f in "${EXPLICIT[@]}"; do
    f="${f#./}"
    case "/$f/" in
      //* | */../* | *\\* | /[A-Za-z]:*)
        if ((JSON)); then
          gap_row outside-read-root "$f" "a named path that is absolute or leaves the read root has no root-relative location, so it was not read"
          continue
        fi
        ;;
      *) ;;
    esac
    if [[ ! -f "$f" ]]; then
      skip_row "$f" "not a readable file"
      gap_row file-unreadable "$f" "the named path is not a readable file under the read root"
      continue
    fi
    FILES+=("$f")
  done
else
  if ! command -v git >/dev/null 2>&1; then
    gap_row tool-missing git "git is not on PATH, so tracked status is unknown and every markdown file under the read root was swept"
  elif ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    gap_row not-a-repository git "$PWD is not a git work tree, so tracked status is unknown and every markdown file under it was swept"
  fi
  tracked="$(git ls-files -z -- '*.md' 2>/dev/null | tr '\0' '\n')"
  if [[ -z "$tracked" && -z "$(git ls-files 2>/dev/null | head -n 1)" ]]; then
    tracked="$(find . -type f -name '*.md' 2>/dev/null | sed 's|^\./||')"
  fi
  while IFS= read -r f; do
    [[ -z "$f" ]] && continue
    [[ "$f" == *.md ]] || continue
    if is_excluded "$f"; then
      skip_row "$f" "excluded by corpus rules"
      continue
    fi
    classify_tier "$f"
    if [[ "$TIER" == "core" && "$TIER_OF" != "core" ]]; then
      skip_row "$f" "outside the core tier"
      continue
    fi
    FILES+=("$f")
  done <<<"$tracked"

  listed=$'\n'"$tracked"$'\n'
  while IFS= read -r r; do
    [[ -z "$r" ]] && continue
    [[ "$listed" == *$'\n'"$r"$'\n'* ]] && continue
    is_excluded "$r" && continue
    classify_tier "$r"
    [[ "$TIER" == "core" && "$TIER_OF" != "core" ]] && continue
    FILES+=("$r")
  done < <(ip_discover_rules .)
fi

# One awk pass over every file: FILE, SECTION, SIGNAL and HINT rows. IP_TIERS
# holds one tier per argument, in argument order. Each relative path is passed
# with a ./ prefix so a name containing = is never read as an awk assignment;
# an absolute path cannot be one and is passed unchanged. FILE total_lines is
# the newline count from one `wc -l` over every file, as before the single awk
# pass, so a last line without a trailing newline is not counted there.
emit_file_facts() {
  local -a args=()
  local f
  for f in "$@"; do
    case "$f" in
      /*) args+=("$f") ;;
      *) args+=("./$f") ;;
    esac
  done
  wc -l -- "${args[@]}" >"$WC_COUNTS" 2>/dev/null </dev/null
  IP_WC_FILE="$WC_COUNTS" awk '
    function flush_section(endline,   markerlist) {
      if (sec_start == 0) return
      printf "SECTION\t%s\t%d\t%d\t%d\t%s\n", path, sec_start, endline, sec_level, sec_head
      if (norm_hits > 0) {
        # Deterministic marker order: `for (k in a)` order is unspecified, so
        # the names are collected and sorted before they are joined.
        delete arr
        n = 0
        for (m in seen_marker) { n++; arr[n] = m }
        for (i = 1; i <= n; i++)
          for (j = i + 1; j <= n; j++)
            if (arr[j] < arr[i]) { t = arr[i]; arr[i] = arr[j]; arr[j] = t }
        markerlist = ""
        for (i = 1; i <= n; i++) markerlist = markerlist (i == 1 ? "" : ",") arr[i]
        printf "SIGNAL\t%s\t%d\t%d\t%s\n", path, sec_start, norm_hits, markerlist
      }
      for (h in hints) printf "HINT\t%s\t%d\t%s\n", path, sec_start, h
      delete seen_marker
      delete hints
      norm_hits = 0
    }
    # One matcher for both language tables: what separates them is which
    # spellings they carry, not how a spelling is matched. Keys are literal, so
    # index() rules a line out before a dynamic regex is built.
    function scan(table,   k) {
      for (k in table)
        if (index($0, k) && $0 ~ ("(^|[^A-Za-z#+])" k "([^A-Za-z#+]|$)")) seen[lsec "\t" table[k]] = 1
    }
    function finish_file(nlines,   s, p) {
      flush_section(nlines)
      for (s in seen) { split(s, p, "\t"); printf "HINT\t%s\t%s\tlang\t%s\n", path, p[1], p[2] }
      delete seen
    }
    # Strips the ./ that emit_file_facts added to a relative path, and nothing
    # from an absolute one.
    function display(name) {
      if (substr(name, 1, 1) != "/") sub(/^\.\//, "", name)
      return name
    }
    function start_file() {
      file = FILENAME
      path = display(file)
      base = NR - 1
      sec_start = 0; sec_level = 0; sec_head = ""; norm_hits = 0; fm = 0; fence = 0; lsec = 0
      delete seen_marker
      delete hints
    }
    BEGIN {
      split(ENVIRON["IP_TIERS"], tiers, "\n")
      # An unopenable file still gets its FILE row, but is not read: some awks
      # abort the whole run on one.
      for (i = 1; i < ARGC; i++) {
        names[i] = ARGV[i]
        if ((getline probe < ARGV[i]) < 0) ARGV[i] = ""
        close(names[i])
      }
      # wc -l prints "<count> <name>" per readable file, then a "total" row
      # when it was given more than one name. Every name passed here starts
      # with ./ or /, so a row named "total" is never a file.
      wcfile = ENVIRON["IP_WC_FILE"]
      while ((getline wl < wcfile) > 0)
        if (match(wl, /^ *[0-9]+ /)) {
          wname = substr(wl, RLENGTH + 1)
          if (wname != "total") wc[wname] = substr(wl, 1, RLENGTH - 1) + 0
        }
      close(wcfile)
      # Config directories and dotfiles that look like extensions but name a
      # location. Measured: `.claude` alone accounted for 840 false hints.
      split(".claude .github .git .work .vscode .idea .venv .cursor .devin " \
            ".windsurf .local .env .gitignore .gitattributes .editorconfig " \
            ".npmrc .nvmrc .dockerignore .clinerules .cursorrules", dd, " ")
      for (i in dd) dotdirs[dd[i]] = 1
      split("must never always required prohibited forbidden", pos, " ")
      # CASE-SENSITIVE, and split into two sets — measured on a 1,137-file
      # corpus where lowercase "go" produced 338 false hints from the ordinary
      # English verb, and "shell"/"bash" produced 675 more from prose about
      # shells rather than about shell scripts.
      #
      # unambiguous[]: spellings that are never ordinary English, so they match
      # in any case. ambiguous[]: language names that collide with common words,
      # matched ONLY in their conventional capitalized form.
      unambiguous["TypeScript"]=".ts"; unambiguous["typescript"]=".ts"
      unambiguous["JavaScript"]=".js"; unambiguous["javascript"]=".js"
      unambiguous["PowerShell"]=".ps1"; unambiguous["powershell"]=".ps1"
      unambiguous["Terraform"]=".tf"; unambiguous["terraform"]=".tf"
      unambiguous["Kotlin"]=".kt"; unambiguous["kotlin"]=".kt"
      unambiguous["Python"]=".py"; unambiguous["python"]=".py"
      unambiguous["csharp"]=".cs"; unambiguous["C#"]=".cs"
      unambiguous["YAML"]=".yml"; unambiguous["yaml"]=".yml"

      ambiguous["Go"]=".go"; ambiguous["Rust"]=".rs"; ambiguous["Swift"]=".swift"
      ambiguous["Java"]=".java"; ambiguous["Ruby"]=".rb"; ambiguous["PHP"]=".php"
      ambiguous["SQL"]=".sql"; ambiguous["Bash"]=".sh"; ambiguous["Shell"]=".sh"

      # One alternation per table set, so most lines skip the per-key loops.
      anypos = ""
      for (i in pos) anypos = anypos (anypos == "" ? "" : "|") pos[i]
      anylang = ""
      for (k in unambiguous) anylang = anylang (anylang == "" ? "" : "|") k
      for (k in ambiguous) anylang = anylang "|" k
    }

    FNR == 1 {
      if (file != "") finish_file(NR - 1 - base)
      start_file()
    }

    # YAML frontmatter: only when it opens on line 1.
    FNR == 1 && $0 == "---" { fm = 1; next }
    fm && $0 == "---" { fm = 0; next }
    fm { next }

    /^[[:space:]]*(```|~~~)/ { fence = !fence; next }
    fence { next }

    /^#+[[:space:]]/ { lsec = FNR }

    /^#{1,6}[[:space:]]/ {
      flush_section(FNR - 1)
      lvl = 0
      while (substr($0, lvl + 1, 1) == "#") lvl++
      sec_start = FNR
      sec_level = lvl
      sec_head = $0
      sub(/^#+[[:space:]]*/, "", sec_head)
      gsub(/\t/, " ", sec_head)
      next
    }

    {
      line = tolower($0)
      # Normative markers. Word-boundary-ish matching without GNU-only \b. The
      # index() test skips building a dynamic regex for a line that cannot match.
      if (line ~ anypos)
        for (i in pos)
          if (index(line, pos[i]) && line ~ ("(^|[^a-z])" pos[i] "([^a-z]|$)")) { norm_hits++; seen_marker[pos[i]] = 1 }
      if (line ~ /(^|[^a-z])do not([^a-z]|$)/)   { norm_hits++; seen_marker["do-not"] = 1 }
      if (line ~ /(^|[^a-z])don'"'"'t([^a-z]|$)/) { norm_hits++; seen_marker["do-not"] = 1 }
      if (line ~ /(^|[^a-z])prefer([^a-z]|$)/)   { norm_hits++; seen_marker["prefer"] = 1 }

      # Glob-derivation hints, taken literally from the text.
      #
      # No interval expressions anywhere below: mawk 1.3.4 panics outright on
      # some interval-plus-escape combinations, and because a fact emitter runs
      # under a skill, that panic is easy to mistake for "this file has no
      # sections". Plain +/* quantifiers behave identically across awks.
      #
      # A leading non-alphanumeric is required so `*.cs` and `` `.cs` `` match
      # while `corpus.md` and `e.g.` do not — a dot mid-word is punctuation, not
      # an extension. Both the full dotted run and its final segment are emitted,
      # so `*.test.ts` yields `.test.ts` AND `.ts`.
      # Three precision rules, each earned from a real over-firing measured on a
      # 1,137-file corpus where `.claude` was the single most common "extension":
      #
      #   1. A token followed by `/` is a DIRECTORY component (`.claude/rules/`),
      #      never an extension.
      #   2. A known config dotdir or dotfile is never an extension, even bare.
      #   3. Real extensions are lowercase. This drops `.NET` and `.DS_Store`
      #      without needing either in a denylist.
      src = " " $0
      while (match(src, /[^A-Za-z0-9]\.[A-Za-z][A-Za-z0-9.]*/)) {
        tok = substr(src, RSTART + 1, RLENGTH - 1)
        after = substr(src, RSTART + RLENGTH, 1)
        sub(/\.+$/, "", tok)
        if (after != "/" && tok ~ /^\.[a-z][a-z0-9.]*$/ && length(tok) < 24 &&
            !(tok in dotdirs)) {
          hints["ext\t" tok] = 1
          if (index(substr(tok, 2), ".") > 0) {
            n = split(tok, segs, ".")
            if (segs[n] != "") hints["ext\t." segs[n]] = 1
          }
        }
        src = substr(src, RSTART + RLENGTH)
      }
      src = $0
      while (match(src, /`[A-Za-z0-9_.\/-]+\/`?/)) {
        tok = substr(src, RSTART + 1, RLENGTH - 1)
        sub(/`$/, "", tok)
        if (tok ~ /\/$/) hints["dir\t" tok] = 1
        src = substr(src, RSTART + RLENGTH)
      }
      # A heading deeper than level 6 is prose to the scan above but still
      # starts a section for the language scan.
      if ($0 !~ /^#+[[:space:]]/ && $0 ~ anylang) {
        scan(unambiguous)
        scan(ambiguous)
      }
    }
    END {
      if (file != "") finish_file(NR - base)
      for (i = 1; i < ARGC; i++)
        printf "FILE\t%s\t%s\t%d\n", display(names[i]), tiers[i], (names[i] in wc ? wc[names[i]] : 0)
    }
  ' "${args[@]}" </dev/null
}

sha256_hex() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum | cut -d' ' -f1
  else
    shasum -a 256 | cut -d' ' -f1
  fi
}

emit_identity() {
  [[ -f "$ID_FILE" ]] || id_die "not a readable file: $ID_FILE"
  local -a starts=() levels=() heads=()
  local kind start level head
  while IFS=$'\t' read -r kind _ start _ level head; do
    [[ "$kind" == SECTION ]] || continue
    starts+=("$start")
    levels+=("$level")
    heads+=("$head")
  done < <(emit_file_facts "$ID_FILE")

  local want=$((10#$ID_START)) idx=-1 i
  for ((i = 0; i < ${#starts[@]}; i++)); do
    if ((starts[i] == want)); then
      idx=$i
      break
    fi
  done
  ((idx >= 0)) || id_die "no section starts at line $want in $ID_FILE"

  local -a elems=("${heads[idx]}")
  local cur="${levels[idx]}"
  for ((i = idx - 1; i >= 0 && cur > 1; i--)); do
    if ((levels[i] < cur)); then
      elems=("${heads[i]}" "${elems[@]}")
      cur="${levels[i]}"
    fi
  done

  local us=$'\x1f' joined="" display="" e claim
  for e in "${elems[@]}"; do
    joined+="${joined:+$us}$e"
    display+="${display:+ > }$e"
  done
  local check="instruction-placement/audit/$ID_DIRECTION"
  if [[ "$ID_DIRECTION" == demote ]]; then
    claim="narrower-scope:$ID_RUNG"
  else
    claim="unloaded-convention:$ID_RUNG"
  fi
  local anchor fid
  anchor="$(printf '%s' "$joined" | sha256_hex)"
  anchor="${anchor:0:8}"
  fid="$(printf '%s' "$check$us$claim$us$ID_FILE$us$anchor" | sha256_hex)"
  printf 'IDENTITY\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$ID_FILE" "$want" "$check" "$claim" "$anchor" "${fid:0:16}" "$display"
}

repo_identity() {
  local url
  url="$(git remote get-url origin 2>/dev/null | tr -d '\r')"
  url="${url%.git}"
  if [[ "$url" =~ ^(https?|ssh)://[^/]+/(.+)$ ]]; then
    printf '%s\n' "${BASH_REMATCH[2]}"
  elif [[ "$url" =~ ^[^@/]+@[^:]+:(.+)$ ]]; then
    printf '%s\n' "${BASH_REMATCH[1]}"
  elif [[ -n "$url" ]]; then
    printf '%s\n' "$url"
  else
    pwd -P
  fi
}

emit_envelope() {
  ((${#FILES[@]} > 0)) || gap_row no-markdown . "no markdown file was left to sweep under the read root"
  local elapsed=$(($(now_ms) - START_MS))
  ((elapsed >= 0)) || elapsed=0
  LC_ALL=C sort -t $'\t' -k1,1 -k2,2 -k3,3n "$ROWS" | LC_ALL=C awk -F'\t' \
    -v repo="$(repo_identity)" -v elapsed="$elapsed" -v gapfile="$GAPS" -v nfiles="${#FILES[@]}" '
    function esc(s,   out, i, c) {
      out = ""
      for (i = 1; i <= length(s); i++) {
        c = substr(s, i, 1)
        if (c == "\\") out = out "\\\\"
        else if (c == "\"") out = out "\\\""
        else if (c < " ") out = out " "
        else out = out c
      }
      return "\"" out "\""
    }
    function str_array(csv,   parts, n, i, out) {
      n = split(csv, parts, ",")
      out = ""
      for (i = 1; i <= n; i++) if (parts[i] != "") out = out (out == "" ? "" : ",") esc(parts[i])
      return "[" out "]"
    }
    function candidate(id, dim, summary, path, line, evidence, conf, metrics) {
      cands = cands (cands == "" ? "" : ",") \
        "{\"id\":" esc(id) ",\"dimension\":\"" dim "\",\"summary\":" esc(summary) \
        ",\"locations\":[{\"path\":" esc(path) (line ? ",\"line\":" line : "") "}]" \
        ",\"evidence\":" esc(evidence) ",\"rung\":3,\"confidence\":\"" conf "\"" \
        ",\"metrics\":{" metrics "},\"size_hint\":\"S\",\"human_gated\":true}"
    }
    $1 == "FILE" { tier[$2] = $3 }
    $1 == "RULE" { scope[$2] = $3; if ($3 == "unscoped") unscoped[++nrules] = $2 }
    $1 == "SECTION" { k = $2 SUBSEP $3; sec[++nsec] = k; spath[k] = $2; sstart[k] = $3; send[k] = $4; slevel[k] = $5; shead[k] = $6 }
    $1 == "SIGNAL" { k = $2 SUBSEP $3; hits[k] = $4; marks[k] = $5 }
    $1 == "HINT" {
      k = $2 SUBSEP $3
      hints[k] = hints[k] (hints[k] == "" ? "" : ",") "{\"kind\":" esc($4) ",\"value\":" esc($5) "}"
      hintvals[k] = hintvals[k] (hintvals[k] == "" ? "" : ", ") $5
    }
    END {
      cands = ""
      for (i = 1; i <= nrules; i++) {
        p = unscoped[i]
        if (!(p in tier)) continue
        candidate("unscoped-rule:" p, "unscoped-rule", "Rule " p " has no paths: glob, so it loads in every session",
          p, 0, p " has no paths: frontmatter, so Claude Code loads it at session start like CLAUDE.md",
          "medium-low", "\"tier\":" esc(tier[p]))
      }
      for (i = 1; i <= nsec; i++) {
        k = sec[i]; p = spath[k]
        if (!(k in hits)) continue
        hinted = (k in hints)
        range = "lines " sstart[k] "-" send[k]
        metrics = "\"tier\":" esc(tier[p]) ",\"start\":" sstart[k] ",\"end\":" send[k] \
          ",\"level\":" slevel[k] ",\"heading\":" esc(shead[k]) \
          ",\"normative_hits\":" hits[k] ",\"markers\":" str_array(marks[k]) \
          ",\"hints\":[" hints[k] "]"
        if (tier[p] == "core" && scope[p] != "scoped" && hinted)
          candidate("demote-section:" p ":" sstart[k], "demote-section",
            "Section \"" shead[k] "\" in " p " names a narrower scope than the file that carries it",
            p, sstart[k],
            "section \"" shead[k] "\" (" range ") of instruction file " p " has " hits[k] \
              " normative marker hit(s) (" marks[k] ") and literally names a narrower scope: " hintvals[k],
            "low", metrics)
        else if (tier[p] != "core")
          candidate("promote-section:" p ":" sstart[k], "promote-section",
            "Section \"" shead[k] "\" in " p " states a convention Claude Code never loads",
            p, sstart[k],
            "section \"" shead[k] "\" (" range ") of " tier[p] " documentation " p \
              ", which Claude Code does not load, has " hits[k] " normative marker hit(s) (" marks[k] ")",
            "low", metrics)
      }
      gaps = ""; ngaps = 0
      while ((getline line < gapfile) > 0) {
        split(line, g, "\t")
        gaps = gaps (ngaps++ ? "," : "") "{\"code\":\"" g[1] "\",\"surface\":" esc(g[2]) ",\"detail\":" esc(g[3]) "}"
      }
      status = ngaps == 0 ? "ok" : (nfiles == 0 ? "gap" : "partial")
      printf "{\"schema_version\":\"candidate-handoff/v1\",\"producer\":{\"plugin\":\"instruction-placement\",\"skill\":\"audit\",\"script\":\"scripts/detect.sh\"}"
      printf ",\"repo\":%s,\"status\":\"%s\",\"elapsed_ms\":%d,\"candidates\":[%s],\"gaps\":[%s]}\n", \
        esc(repo), status, elapsed, cands, gaps
    }'
}

if ((IDENTITY)); then
  emit_identity
  exit 0
fi

TIERS=""
for f in "${FILES[@]}"; do
  classify_tier "$f"
  TIERS+="$TIER_OF"$'\n'
done
if ((${#FILES[@]} > 0)); then
  IP_TIERS="$TIERS" emit_file_facts "${FILES[@]}" >>"$ROWS"
fi

RULE_COUNT=0
while IFS= read -r rule; do
  [[ -z "$rule" ]] && continue
  globs="$(ip_parse_paths "$rule" | paste -sd, -)"
  if [[ -n "$globs" ]]; then
    printf 'RULE\t%s\tscoped\t%s\n' "$rule" "$globs" >>"$ROWS"
  else
    printf 'RULE\t%s\tunscoped\t-\n' "$rule" >>"$ROWS"
  fi
  RULE_COUNT=$((RULE_COUNT + 1))
done < <(ip_discover_rules .)

if ((JSON)); then
  emit_envelope
  exit 0
fi

SECTION_COUNT="$(grep -c '^SECTION	' "$ROWS" || true)"

LC_ALL=C sort "$SKIP_ROWS" 2>/dev/null
LC_ALL=C sort "$ROWS"
printf 'SUMMARY\t%s\t%s\t%s\t%s\n' \
  "${#FILES[@]}" "$SKIPPED" "$SECTION_COUNT" "$RULE_COUNT"

exit 0
