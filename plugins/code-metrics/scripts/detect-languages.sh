#!/usr/bin/env bash
# Exit: 0 classified (an empty result is still 0); 2 usage or environment error.
set -euo pipefail

USAGE="$(
  cat <<'EOF'
Classify files into the plugin's languages; prints one <language><TAB><file> line per file.
  detect-languages.sh [--globs <language>=<glob>[,<glob>...]]... [--disable <language>]... [--paths-from <file>] [--] <file>...
  --globs <language>=<glob>  replace the language's extension mapping with these globs
  --disable <language>       turn a language off
  --paths-from <file>        read the file list from a file, one path per line
Exit: 0 classified (an empty result is still 0); 2 usage or environment error.
EOF
)"

SCRIPT_DIR="$(cd "${BASH_SOURCE[0]%/*}" && pwd)"
PATHGLOB="$SCRIPT_DIR/pathglob.py"

usage() {
  cm_usage_banner --usage "$USAGE"
}

# shellcheck source=python-resolve.sh
source "$SCRIPT_DIR/python-resolve.sh"
# shellcheck source=entry-common.sh
source "$SCRIPT_DIR/entry-common.sh"

EXT_MAP="ts=typescript tsx=typescript mts=typescript cts=typescript \
js=typescript jsx=typescript mjs=typescript cjs=typescript \
py=python pyi=python sh=bash bash=bash go=go cs=dotnet"

declare -A LANGUAGE_GLOBS=()
declare -A DISABLED=()
PATHS_FILES=()
FILES=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --globs)
      [[ $# -ge 2 && "$2" == *=* ]] || {
        usage
        exit 2
      }
      LANGUAGE_GLOBS["${2%%=*}"]="${2#*=}"
      shift 2
      ;;
    --disable)
      [[ $# -ge 2 ]] || {
        usage
        exit 2
      }
      DISABLED["$2"]=1
      shift 2
      ;;
    --paths-from)
      [[ $# -ge 2 ]] || {
        usage
        exit 2
      }
      [[ -f "$2" ]] || {
        printf 'detect-languages.sh: path list does not exist: %s\n' "$2" >&2
        exit 2
      }
      PATHS_FILES+=("$2")
      shift 2
      ;;
    --help | -h)
      usage
      exit 0
      ;;
    --)
      shift
      FILES+=("$@")
      break
      ;;
    -*)
      usage
      exit 2
      ;;
    *)
      FILES+=("$1")
      shift
      ;;
  esac
done

FILE_LIST="$(mktemp)"
trap 'rm -f "$FILE_LIST"' EXIT
for pf in "${PATHS_FILES[@]+${PATHS_FILES[@]}}"; do
  cat "$pf" >>"$FILE_LIST"
  printf '\n' >>"$FILE_LIST"
done
if [[ ${#FILES[@]} -gt 0 ]]; then
  printf '%s\n' "${FILES[@]}" >>"$FILE_LIST"
fi
[[ -s "$FILE_LIST" ]] || exit 0

DISABLED_CSV=""
for lang in "${!DISABLED[@]}"; do
  DISABLED_CSV+="${lang},"
done

if [[ ${#LANGUAGE_GLOBS[@]} -eq 0 ]]; then
  awk -v disabled="$DISABLED_CSV" -v ext_map="$EXT_MAP" '
    BEGIN {
      n = split(disabled, darr, ",")
      for (i = 1; i <= n; i++) if (darr[i] != "") off[darr[i]] = 1
      n = split(ext_map, pairs, " ")
      for (i = 1; i <= n; i++) { split(pairs[i], pair, "="); ext_lang[pair[1]] = pair[2] }
    }
    NF == 0 { next }
    {
      norm = $0
      gsub(/\\/, "/", norm)
      base = norm
      sub(/^.*\//, "", base)
      lang = "other"
      if (index(base, ".") > 0) {
        ext = base
        sub(/^.*\./, "", ext)
        ext = tolower(ext)
        if (ext in ext_lang) lang = ext_lang[ext]
      }
      if (!(lang in off)) printf "%s\t%s\n", lang, norm
    }
  ' "$FILE_LIST"
  exit 0
fi

PY=()
set +e
cm_resolve_python
resolved_rc=$?
set -e
if [[ $resolved_rc -ne 0 ]]; then
  echo "detect-languages.sh: Python ${CM_PYTHON_FLOOR}+ not found (tried python3, python, py -3); needed for --globs matching" >&2
  exit 2
fi

GLOB_SPECS=()
for language in "${!LANGUAGE_GLOBS[@]}"; do
  GLOB_SPECS+=("${language}=${LANGUAGE_GLOBS[$language]}")
done
"${PY[@]}" -I -c '
import importlib.util, re, sys

pathglob_path, list_path, disabled_csv, ext_pairs = sys.argv[1:5]
glob_specs = sys.argv[5:]
spec = importlib.util.spec_from_file_location("pathglob", pathglob_path)
pg = importlib.util.module_from_spec(spec)
spec.loader.exec_module(pg)

ext_map = dict(pair.split("=") for pair in ext_pairs.split())
disabled = {x for x in disabled_csv.split(",") if x}
compiled = []
overridden = set()
for item in glob_specs:
    lang, pats = item.split("=", 1)
    overridden.add(lang)
    for pat in pats.split(","):
        if not pat:
            continue
        try:
            compiled.append((lang, re.compile(pg.translate(pat))))
        except re.error as exc:
            sys.stderr.write(f"detect-languages.sh: language {lang}: the glob {pat} could not be used: {exc}\n")
            sys.exit(2)

with open(list_path, encoding="utf-8", errors="surrogateescape") as fh:
    files = [line.rstrip("\r\n") for line in fh if line.strip()]

out = sys.stdout
for raw in files:
    norm = raw.replace("\\", "/")
    pg_norm = pg._normalize(raw)
    matched = None
    for lang, regex in compiled:
        if regex.match(pg_norm):
            matched = lang
    if matched is not None:
        lang = matched
    else:
        base = norm.rsplit("/", 1)[-1]
        ext = base.rsplit(".", 1)[-1].lower() if "." in base else ""
        lang = ext_map.get(ext, "other")
        if lang in overridden:
            lang = ""
    if not lang or lang in disabled:
        continue
    out.write(f"{lang}\t{norm}\n")
' "$PATHGLOB" "$FILE_LIST" "$DISABLED_CSV" "$EXT_MAP" "${GLOB_SPECS[@]}"
