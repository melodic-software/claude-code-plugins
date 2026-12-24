#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 || -z "$1" || "$1" == -* ]]; then
  echo "usage: added-lines.sh <base>" >&2
  exit 2
fi
base="$1"

git rev-parse --is-inside-work-tree >/dev/null 2>&1 || {
  echo "added-lines.sh: not inside a git work tree" >&2
  exit 2
}
cd "$(git rev-parse --show-toplevel)"
git rev-parse --verify --quiet "$base^{commit}" >/dev/null || {
  echo "added-lines.sh: unknown base" >&2
  exit 2
}
mb="$(git merge-base "$base" HEAD)" || {
  echo "added-lines.sh: no merge base with HEAD" >&2
  exit 2
}

records=()
while IFS= read -r -d '' field; do
  records+=("$field")
done < <(git diff --no-ext-diff --no-textconv -z -M --name-status "$mb")
wait "$!" || {
  echo "added-lines.sh: git diff --name-status failed; no rows printed" >&2
  exit 2
}

if [[ "${records[*]-}" =~ [[:cntrl:]] ]]; then
  echo "added-lines.sh: a changed path holds a control character; no rows printed" >&2
  exit 2
fi

rows="$(git -c core.quotePath=false diff --no-ext-diff --no-textconv -U0 -M --no-color \
  --submodule=short --src-prefix=a/ --dst-prefix=b/ "$mb" | LC_ALL=C awk '
  /^diff --git / { header = 1; next }
  header && /^\+\+\+ / {
    path = substr($0, 5)
    sub(/\t$/, "", path)
    if (path ~ /^"/) {
      path = substr(path, 2, length(path) - 2)
      gsub(/\\\\/, "\001", path)
      gsub(/\\"/, "\"", path)
      gsub(/\001/, "\\", path)
    }
    path = substr(path, 3)
    next
  }
  /^@@ / {
    header = 0
    n = split(substr($3, 2), span, ",")
    if ($3 !~ /^\+[0-9]+(,[0-9]+)?$/ || $4 != "@@") {
      print "added-lines.sh: a hunk header is not git'\''s @@ form; no rows trusted" >"/dev/stderr"
      exit 2
    }
    count = n > 1 ? span[2] : 1
    if (count > 0) printf "%s\t%s\t%s\n", span[1], count, path
  }
')" || {
  echo "added-lines.sh: git diff failed; no rows trusted" >&2
  exit 2
}
[[ -z "$rows" ]] || printf '%s\n' "$rows"
exit 0
