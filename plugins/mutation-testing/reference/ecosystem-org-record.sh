#!/usr/bin/env bash
# GENERATED from docs/contracts/ecosystem-resolution/ecosystem-org-record.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.

ORG_RECORDS=docs/conventions/ecosystems
ORG_CONFIG=docs/conventions/source-control.yaml
ORG_COPY_NOTE='A copy of the records in this repository is not a fix, nor is one on another branch there: nothing reads it.'
ORG_FETCH="git fetch origin '+refs/heads/*:refs/remotes/origin/*' && git remote set-head origin --auto"
ORG_REPOSITORY_RE='^[A-Za-z0-9_-][A-Za-z0-9_.-]*/[A-Za-z0-9_-][A-Za-z0-9_.-]*$'
ORG_ECOSYSTEM_RE='^[a-z0-9]+(-[a-z0-9]+)*$'

convention_value() {
  awk -v k="$1" 'index($0, k) == 1 && substr($0, length(k) + 1) ~ /^[[:space:]]*:/ {
      v = $0; sub(/^[^:]*:[[:space:]]*/, "", v); sub(/^#.*$/, "", v); sub(/[[:space:]]+#.*$/, "", v)
      sub(/[[:space:]\r]+$/, "", v); gsub(/^["\047]|["\047]$/, "", v); print v; exit
    }'
}

standards_checkout() {
  local dir="${STANDARDS_DIR:-}"
  [[ "$1" =~ $ORG_REPOSITORY_RE ]] || return 1
  if [[ -z "$dir" ]]; then
    dir="$(org_git . config --path --get ghq.root)"
    dir="${dir%$'\r'}"
    dir="${dir:-${HOME:-}/ghq}/github.com/$1"
  fi
  (CDPATH='' cd -- "$dir" 2>/dev/null && pwd)
}

org_note() { printf 'ecosystem-org-record: %s\n' "$1" >&2; }

org_git() (
  unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR
  root="$1"
  shift
  GIT_NO_LAZY_FETCH=1 git --no-pager -c core.fsmonitor=false -c core.hooksPath=/dev/null -C "$root" "$@" 2>/dev/null
)

org_default_branch() {
  local ref
  ref="$(org_git "$1" symbolic-ref --quiet refs/remotes/origin/HEAD)" || ref=refs/remotes/origin/main
  printf '%s\n' "$ref"
}

find_org_records() {
  local root="$1" ref="${2:-}" text here=""
  ORG_REPOSITORY=""
  [[ ! -f "$root/$ORG_CONFIG" ]] || here="$(convention_value standards_repository <"$root/$ORG_CONFIG")"
  [[ -n "$ref" ]] || ref="$(org_default_branch "$root")"
  if ! org_git "$root" rev-parse --verify --quiet "$ref^{commit}" >/dev/null; then
    if [[ -z "$here" ]]; then
      org_note "no organization records: $ORG_CONFIG names no standards_repository."
      return 3
    fi
    org_note "no organization records: cannot read $ORG_CONFIG at ${ref#refs/remotes/}, and only that commit may name standards_repository, since the records hold commands that run. Fix: $ORG_FETCH."
    return 4
  fi
  text="$(org_git "$root" cat-file blob "$ref:$ORG_CONFIG")" || text=""
  ORG_REPOSITORY="$(convention_value standards_repository <<<"$text")"
  if [[ -z "$ORG_REPOSITORY" ]]; then
    if [[ -z "$here" ]]; then
      org_note "no organization records: $ORG_CONFIG names no standards_repository."
      return 3
    fi
    org_note "no organization records: $ORG_CONFIG names standards_repository in this work tree, not at ${ref#refs/remotes/}. Fix: merge it there, then run $ORG_FETCH; no local edit replaces the merge."
    return 4
  fi
  if ! [[ "$ORG_REPOSITORY" =~ $ORG_REPOSITORY_RE ]]; then
    org_note "no organization records: standards_repository in $ORG_CONFIG at ${ref#refs/remotes/} is $(printf '%q' "$ORG_REPOSITORY"), not <owner>/<repo>. Fix: name the repository there."
    return 4
  fi
  find_org_tree
}

org_missing_objects_note() {
  org_note "no organization records: this partial clone lacks files of $ORG_RECORDS at $ORG_REF. Fix: git -C $(printf '%q' "$ORG_CLONE") grep -c '' $ORG_REF -- $ORG_RECORDS, which downloads all of them. $ORG_COPY_NOTE"
}

find_org_tree() {
  local ref files mode type oid name
  ORG_CLONE="" ORG_REF="" ORG_TREE="" ORG_BLOBS=""
  if ! ORG_CLONE="$(standards_checkout "$ORG_REPOSITORY")" ||
    [[ "$(org_git "$ORG_CLONE" rev-parse --is-inside-work-tree --show-prefix)" != true ]]; then
    if [[ -n "${STANDARDS_DIR:-}" ]]; then
      org_note "no organization records: STANDARDS_DIR $(printf '%q' "$STANDARDS_DIR") is not the top folder of a git clone. Fix: set it to a clone of $ORG_REPOSITORY. $ORG_COPY_NOTE"
    else
      org_note "no organization records: the ghq root has no clone of $ORG_REPOSITORY. Fix: ghq get --update $ORG_REPOSITORY. $ORG_COPY_NOTE"
    fi
    return 4
  fi
  ref="$(org_default_branch "$ORG_CLONE")"
  ORG_REF="${ref#refs/remotes/}"
  if files="$(org_git "$ORG_CLONE" ls-tree -r "$ref" -- "$ORG_RECORDS")"; then
    ORG_TREE="$(org_git "$ORG_CLONE" rev-parse --verify --quiet "$ref:$ORG_RECORDS")"
    while read -r mode type oid name; do
      name="${name#"$ORG_RECORDS/"}"
      [[ "$mode $type" != 100*' blob' || "$name" != *.org.yaml || ! "${name%.org.yaml}" =~ $ORG_ECOSYSTEM_RE ]] ||
        ORG_BLOBS+="$oid ${name%.org.yaml}"$'\n'
    done <<<"$files"
  elif org_git "$ORG_CLONE" rev-parse --verify --quiet "$ref^{commit}" >/dev/null; then
    org_missing_objects_note
    return 4
  fi
  if [[ -z "$ORG_BLOBS" ]]; then
    org_note "no organization records: $(printf '%q' "$ORG_CLONE") has no $ORG_RECORDS/*.org.yaml at $ORG_REF, the only place they are read from. Fix: in that clone run $ORG_FETCH. $ORG_COPY_NOTE"
    return 4
  fi
}

org_temp_exports() { printf '%s/ecosystem-org-records-%s' "${TMPDIR:-/tmp}" "$UID"; }

export_org_file() {
  local git_folder="$ORG_CLONE/.git" own
  [[ -d "$git_folder" ]] || git_folder="$(org_git "$ORG_CLONE" rev-parse --path-format=absolute --git-common-dir)"
  export_org_file_into "${git_folder%$'\r'}/ecosystem-org-records" "$@" && return
  own="$(org_temp_exports)"
  mkdir -m 700 "$own" 2>/dev/null
  [[ -O "$own" && ! -L "$own" ]] && export_org_file_into "$own" "$@"
}

export_org_file_into() {
  local folder="$1/$2" name="$3" text="$4" tmp
  [[ -d "$folder" ]] || mkdir -p "$folder" 2>/dev/null
  folder="$(CDPATH='' cd -- "$folder" 2>/dev/null && { pwd -W 2>/dev/null || pwd; })" || return 1
  ORG_FILE="$folder/$name"
  if [[ ! -f "$ORG_FILE" || "$(<"$ORG_FILE")" != "$text" ]]; then
    tmp="$(mktemp "$folder/.tmp.XXXXXX" 2>/dev/null)" || return 1
    if ! { printf '%s\n' "$text" >"$tmp" && mv -f "$tmp" "$ORG_FILE" 2>/dev/null; }; then
      rm -f "$tmp"
      return 1
    fi
  fi
}

org_record_globs() {
  awk '
    function flush_item() {
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", item)
      if (item != "") print item
      item = ""
    }
    /^[[:space:]]*(#|$)/ { next }
    /^[^[:space:]-]/ {
      on = /^["\047]?globs["\047]?[[:space:]]*:/
      sub(/^[^:]*:/, "")
      flow = on && /^[[:space:]]*\[/
    }
    on {
      if (!flow) sub(/^[[:space:]]*-[[:space:]]+/, "")
      quote = ""; before = " "
      for (i = 1; i <= length($0); i++) {
        c = substr($0, i, 1)
        if (quote != "") { if (c == quote) quote = ""; else item = item c }
        else if (c ~ /["\047]/ && item ~ /^[[:space:]]*$/) quote = c
        else if (c == "#" && before ~ /[[:space:]]/) break
        else if (flow && c ~ /[][,]/) flush_item()
        else item = item c
        before = c
      }
      flush_item()
    }'
}

org_globs_match() {
  local glob files specs=()
  while IFS= read -r glob; do
    [[ "$glob" == */* ]] || specs+=(":(top,glob)**/$glob")
    specs+=(":(top)${glob#/}" ":(top,glob)${glob#/}")
  done <<<"$2"
  for files in --cached --others; do
    [[ -z "$(org_git "$1" ls-files "$files" --exclude-standard -- "${specs[@]}" | head -n 1)" ]] || return 0
  done
  return 1
}

list_org_records() {
  local oid id text globs rel rows=""
  while read -r oid id; do
    [[ -n "$id" && "${2:-$id}" == "$id" ]] || continue
    rel="$ORG_RECORDS/$id.org.yaml"
    if ! text="$(org_git "$ORG_CLONE" cat-file blob "$oid")"; then
      org_missing_objects_note
      return 4
    fi
    globs="$(org_record_globs <<<"$text")"
    if [[ -z "$globs" ]]; then
      org_note "no organization records: $rel has no globs, so nothing says which repositories it is for. Fix: list its file patterns under globs in $ORG_REPOSITORY, merge that, then in $(printf '%q' "$ORG_CLONE") run $ORG_FETCH. $ORG_COPY_NOTE"
      return 4
    fi
    org_globs_match "$1" "$globs" || continue
    if ! export_org_file "$ORG_TREE" "$id.org.yaml" "$text"; then
      org_note "no organization records: cannot write a copy of $rel for its readers, neither in the git folder of $(printf '%q' "$ORG_CLONE") nor in $(printf '%q' "$(org_temp_exports)"). Fix: make one of the two writable for this process. $ORG_COPY_NOTE"
      return 4
    fi
    rows+="$(printf '%s\t%s\t%s:%s' "$id" "$ORG_FILE" "$ORG_REPOSITORY" "$rel")"$'\n'
  done <<<"$ORG_BLOBS"
  [[ -n "$rows" || -z "${2:-}" ]] || return 1
  printf '%s' "$rows"
}

org_record_usage() {
  cat <<'USAGE'
Find the organization's ecosystem records in its standards repository.

Usage: ecosystem-org-record.sh [--root <dir>] [--ref <commit>] [<ecosystem>]

  <ecosystem>  print the row of that ecosystem's record if its globs match a file of the repository;
               without it, print the row of each record whose globs do
  --root       a folder in the repository; default: the current directory
  --ref        the commit that names the standards repository; default: origin's default branch

A row is <ecosystem><TAB><absolute path><TAB><owner>/<repo>:<path in that repository>.
The records hold commands that run, so only merged text counts. The repository is the
standards_repository of docs/conventions/source-control.yaml at --ref, never in the work tree.
The records are those on origin's default branch in its clone, never the files checked out there.
The clone is STANDARDS_DIR, else the one under the ghq root. Nothing is fetched. The path is an
export of the record, in that clone's git folder or, where that is read-only, in the temporary
folder: read it, do not edit it.

Exit 0: printed, or no record matches. 1: no record for <ecosystem>, or its globs match no file.
2: usage. 3: the repository names no standards repository. 4: it names one whose records cannot
be read. Exits 3 and 4 put one line on standard error; 4's line holds the fix.
USAGE
}

org_record_main() {
  local root=. ref="" want=""
  while (($#)); do
    case "$1" in
      -h | --help)
        org_record_usage
        return 0
        ;;
      --root | --ref)
        [[ -n "${2:-}" ]] || {
          org_note "$1 needs a value"
          return 2
        }
        if [[ "$1" == --root ]]; then root="$2"; else ref="$2"; fi
        shift
        ;;
      *)
        [[ -z "$want" && "$1" =~ $ORG_ECOSYSTEM_RE ]] || {
          org_note "$(printf '%q' "$1") is not one ecosystem id (lowercase words joined by hyphens); see --help"
          return 2
        }
        want="$1"
        ;;
    esac
    shift
  done
  root="$(org_git "$root" rev-parse --show-toplevel || printf '%s' "$root")"
  root="${root%$'\r'}"
  find_org_records "$root" "$ref" || return
  list_org_records "$root" "$want"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  org_record_main "$@"
fi
