#!/usr/bin/env bash
set -euo pipefail
shopt -s inherit_errexit

usage() {
  cat <<'EOF'
Usage: check-map.sh <control-skill-dir> [--root <repository-root>]

Checks a control skill's structure and prints `<rule> | <path> | <detail>` per finding.
--root   where index source globs resolve (default: the project holding .claude/, for a
         <project>/.claude/skills/<name> directory; else the git top level)
EOF
}

dir="" root=""
while (($#)); do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    --root)
      [[ $# -ge 2 ]] || {
        echo "check-map.sh: --root needs a value" >&2
        exit 2
      }
      root="$2"
      shift 2
      ;;
    -*)
      echo "check-map.sh: unknown argument: $1" >&2
      exit 2
      ;;
    *)
      [[ -z "$dir" ]] || {
        echo "check-map.sh: one control skill directory only" >&2
        exit 2
      }
      dir="$1"
      shift
      ;;
  esac
done

[[ -n "$dir" ]] || {
  usage >&2
  exit 2
}
[[ -d "$dir" ]] || {
  echo "check-map.sh: not a directory: $dir" >&2
  exit 2
}
[[ -f "$dir/SKILL.md" ]] || {
  echo "check-map.sh: no SKILL.md in $dir" >&2
  exit 2
}
dir="$(cd "$dir" && pwd)"
if [[ -z "$root" ]]; then
  if [[ "$(basename "$(dirname "$(dirname "$dir")")")" == .claude ]]; then
    root="$(cd "$dir/../../.." && pwd)"
  elif ! root="$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null)"; then
    echo "check-map.sh: $dir is not under .claude/skills/ or in a git repository; pass --root" >&2
    exit 2
  fi
fi
[[ -d "$root" ]] || {
  echo "check-map.sh: not a directory: $root" >&2
  exit 2
}

root_real="$(cd "$root" && pwd -P)"
SECTIONS=("Parts" "Sub-features" "Entry points" "Reset" "Drive" "Gotchas")

finding() { printf '%s | %s | %s\n' "$1" "$2" "$3"; }
trim() {
  local s="$1"
  s="${s#"${s%%[![:space:]]*}"}"
  printf '%s' "${s%"${s##*[![:space:]]}"}"
}
unfenced() { awk '/^[[:space:]]*(```|~~~)/ { fence = !fence; next } !fence' "$1"; }
h2s() { unfenced "$1" | sed -n 's/^## \(.*[^[:space:]]\)[[:space:]]*$/\1/p'; }
section_lines() {
  awk -v h="## $2" -v keep="${3:-}" '
    /^[[:space:]]*(```|~~~)/ { fence = !fence; next }
    !fence && /^## / { sub(/[[:space:]]+$/, ""); inside = ($0 == h); next }
    inside && (!fence || keep == "fenced")' "$1"
}
entry_lines() { section_lines "$1" "Entry points" | awk NF; }
drive_steps() {
  section_lines "$1" Drive | awk '
    /^([-*+]|[0-9]+[.)])[[:space:]]/ { if (step != "") print step; step = $0; next }
    !NF { next }
    step != "" && /^[[:space:]]/ { sub(/^[[:space:]]+/, " "); step = step $0; next }
    { if (step != "") print step; step = "" }
    END { if (step != "") print step }'
}
part_names() {
  section_lines "$1" Parts | awk '
    !sub(/^([-*+]|[0-9]+[.)])[[:space:]]+/, "") { next }
    {
      name = ""
      if (match($0, /^`[^`[:space:]]+`/)) name = substr($0, 2, RLENGTH - 2)
      else if (match($0, /^\*\*[^*[:space:]]+\*\*/)) name = substr($0, 3, RLENGTH - 4)
      else if (match($0, /^[^`*:[:space:]]+:/)) name = substr($0, 1, RLENGTH - 1)
      sub(/[.:]$/, "", name)
      if (name != "") print name
    }'
}

declare -A features=() indexed=()
while IFS= read -r f; do features["$f"]=readme; done < <(cd "$dir" && find features -mindepth 2 -type f -name README.md 2>/dev/null | LC_ALL=C sort)
for f in "${!features[@]}"; do
  d="$(dirname "$(dirname "$f")")"
  while [[ "$d" == features/* ]]; do
    key="$d/README.md"
    [[ -z "${features[$key]:-}" ]] || {
      unset 'features[$f]'
      break
    }
    d="$(dirname "$d")"
  done
done
while IFS= read -r f; do features["$f"]=legacy; done < <(cd "$dir" && find features -mindepth 1 -maxdepth 1 -type f -name '*.md' 2>/dev/null | LC_ALL=C sort)

while IFS= read -r line; do
  IFS='|' read -r -a fields <<<"$line"
  path="$(trim "${fields[1]:-}")"
  if [[ "$path" != features/?* ]]; then
    finding index-form SKILL.md "$line"
    continue
  fi
  if [[ -n "${indexed[$path]:-}" ]]; then
    finding index-duplicate SKILL.md "$path is indexed more than once"
    continue
  fi
  indexed["$path"]=1
  if [[ ! -f "$dir/$path" ]]; then
    finding index-dead SKILL.md "$path does not exist"
  elif [[ "${features[$path]:-}" == readme ]]; then
    count="$(trim "${fields[2]:-}")"
    count="$(trim "${count#entry points:}")"
    actual="$(entry_lines "$dir/$path" | wc -l | tr -d ' ')"
    [[ "$count" == "$actual" ]] || finding index-entry-count SKILL.md "$path: index says $count, the file has $actual"
  fi
  sources="$(trim "${fields[3]:-}")"
  sources="${sources#sources:}"
  IFS=',' read -r -a globs <<<"$sources"
  for glob in "${globs[@]}"; do
    glob="$(trim "$glob")"
    [[ -n "$glob" ]] || continue
    prefix="${glob%%[*?]*}"
    [[ "$prefix" == */ ]] || prefix="$(dirname "$prefix")"
    real="$(cd "$root/$prefix" 2>/dev/null && pwd -P)" || real="$root_real"
    if [[ "$glob" == /* || "/$glob/" == */../* || ("$real" != "$root_real" && "$real" != "$root_real"/*) ]]; then
      finding index-glob SKILL.md "$path: $glob leaves the project root"
      continue
    fi
    hits="$(
      cd "$root"
      shopt -s globstar nullglob
      IFS=''
      pattern="${glob//'['/'[[]'}"
      # shellcheck disable=SC2206 # false-positive: the glob must expand, and IFS='' stops word splitting
      matches=($pattern)
      n=0
      for m in "${matches[@]}"; do [[ -e "$m" ]] && n=$((n + 1)); done
      printf '%s' "$n"
    )"
    [[ "$hits" != 0 ]] || finding index-glob SKILL.md "$path: $glob matches no file"
  done
done < <(unfenced "$dir/SKILL.md" | { grep -E '^- .*\|[[:space:]]*(features/|entry points:)' || true; })

feature_list=()
((${#features[@]} == 0)) || mapfile -t feature_list < <(printf '%s\n' "${!features[@]}" | LC_ALL=C sort)
for f in "${feature_list[@]}"; do
  [[ -n "${indexed[$f]:-}" ]] || finding index-missing "$f" "no index line names this feature file"
  [[ "${features[$f]}" == readme ]] || continue

  mapfile -t have < <(h2s "$dir/$f")
  declare -A seen=()
  present=()
  for h in "${have[@]}"; do
    seen["$h"]=1
    is_known=0
    for s in "${SECTIONS[@]}"; do [[ "$h" == "$s" ]] && is_known=1; done
    if ((is_known)); then present+=("$h"); else finding section-extra "$f" "## $h"; fi
  done
  want=()
  for s in "${SECTIONS[@]}"; do
    if [[ -n "${seen[$s]:-}" ]]; then want+=("$s"); else finding section-missing "$f" "## $s"; fi
  done
  [[ "${present[*]}" == "${want[*]}" ]] || finding section-order "$f" "$(
    IFS=,
    printf '%s' "${present[*]}"
  )"

  while IFS= read -r entry; do
    e="$(trim "$entry")"
    if [[ "$e" =~ not\ driven:[[:space:]]*[^[:space:]] ]]; then
      :
    elif [[ "$e" =~ not\ driven:?$ ]]; then
      finding entry-reason "$f" "$e"
    elif [[ "$e" =~ (^|[^[:alnum:]_-])driven$ ]]; then
      :
    else
      finding entry-marker "$f" "$e"
    fi
  done < <(entry_lines "$dir/$f")

  while IFS= read -r step; do
    [[ "$step" =~ Result:[[:space:]]*[^[:space:]] ]] || finding drive-result "$f" "$step"
  done < <(drive_steps "$dir/$f")

  while IFS= read -r part; do
    finding part-duplicate "$f" "## Parts names $part more than once"
  done < <(part_names "$dir/$f" | LC_ALL=C sort | uniq -d)
done

# shellcheck disable=SC2016 # the backticks are the Markdown code-span delimiter, not a substitution
link_targets() { unfenced "$1" | sed 's/`[^`]*`//g' | { grep -oE '\]\([^)]+\)' || true; } | sed 's/^](//; s/)$//'; }
while IFS= read -r md; do
  base="$(dirname "$dir/$md")"
  while IFS= read -r target; do
    target="${target%% *}"
    target="${target#<}"
    target="${target%>}"
    target="${target%%#*}"
    [[ -n "$target" ]] || continue
    [[ "$target" =~ ^[A-Za-z][A-Za-z0-9+.-]*: ]] && continue
    [[ -e "$base/$target" ]] || finding link "$md" "$target does not resolve"
  done < <(link_targets "$dir/$md")
done < <(cd "$dir" && find . \( -name node_modules -o -name '.?*' \) -prune -o -type f -name '*.md' -print | sed 's|^\./||' | LC_ALL=C sort)

if [[ -d "$dir/shared" ]]; then
  while IFS= read -r item; do
    name="${item#shared/}"
    # shellcheck disable=SC2016 # $ is a regex character to escape, not an expansion
    escaped="$(printf '%s' "$name" | sed 's/[][\.*^$()+?{}|]/\\&/g')"
    users=()
    ((${#feature_list[@]} == 0)) || mapfile -t users < <(cd "$dir" && grep -lE "shared/$escaped([^A-Za-z0-9._-]|\$)" "${feature_list[@]}")
    ((${#users[@]} >= 2)) || finding shared-use "$item" "named by ${#users[@]} feature file(s); shared/ holds only what two or more use"
    readme="$dir/$item"
    [[ -d "$readme" ]] && readme="$readme/README.md"
    if [[ ! -f "$readme" ]]; then
      finding shared-why "$item" "no README.md"
    elif ! grep -qiE '^[[:space:]]*(#|//|--|<!--)?[[:space:]]*why shared:[[:space:]]*[^[:space:]]' "$readme"; then
      finding shared-why "$item" "no 'Why shared: <reason>' line"
    fi
  done < <(cd "$dir" && find shared -mindepth 1 -maxdepth 1 -not -name '.*' | LC_ALL=C sort)
fi

HUB_BUDGET=16000 FEATURE_BUDGET=4000
over_budget() {
  local chars
  chars="$(LC_ALL=C tr -d '\200-\277' <"$dir/$1" | wc -c | tr -d ' ')"
  ((chars <= $2)) || finding size-budget "$1" "$chars characters, budget $2"
}
over_budget SKILL.md "$HUB_BUDGET"
while IFS= read -r md; do over_budget "$md" "$FEATURE_BUDGET"; done < <(
  cd "$dir" && {
    find features -mindepth 1 -maxdepth 1 -type f -name '*.md'
    find features \( -name node_modules -o -name '.?*' \) -prune -o -type f -path 'features/*/*' -name README.md -print
  } 2>/dev/null | LC_ALL=C sort
)

# shellcheck disable=SC2016 # the backticks are the Markdown code-span delimiter, not a substitution
ready_commands() {
  awk '
    /^[[:space:]]*(```|~~~)/ { fence = !fence; next }
    !fence && /^## / { inside = ($0 ~ /^## Ready[[:space:]]*$/); next }
    !inside || !NF { next }
    fence || index($0, "`") == 0 { print; next }
    {
      line = $0
      while (match(line, /`[^`]+`/)) {
        print substr(line, RSTART + 1, RLENGTH - 2)
        line = substr(line, RSTART + RLENGTH)
      }
    }' "$1"
}
LISTING_RE='^((docker|podman|nerdctl)[[:space:]]+(ps|container[[:space:]]+(ls|list|ps)|compose[[:space:]]+ps)|docker-compose[[:space:]]+ps|kubectl[[:space:]]+get|systemctl[[:space:]]+list-units)([[:space:]]|$)'
KUBECTL_VALUE_FLAGS=' -n -l -o -L -s -v --namespace --selector --output --field-selector --label-columns
  --sort-by --context --kubeconfig --cluster --user --server --template --chunk-size --request-timeout
  --as --as-group --as-uid --token --cache-dir --certificate-authority --client-certificate --client-key
  --tls-server-name --username --password --subresource --profile --profile-output --v '
kubectl_names_object() {
  local -a words
  local w types=0 skip=0
  named=1
  read -r -a words <<<"$1"
  for w in "${words[@]:2}"; do
    if ((skip)); then
      skip=0
      continue
    fi
    case "$w" in
      -f | -k | --filename | --filename=* | --kustomize | --kustomize=* | --raw | --raw=*) return 0 ;;
      -*) [[ "$KUBECTL_VALUE_FLAGS" == *[[:space:]]"$w"[[:space:]]* ]] && skip=1 ;;
      */*) return 0 ;;
      *) types=$((types + 1)) ;;
    esac
  done
  named=$((types > 1))
}
while IFS= read -r cmd; do
  last="$(printf '%s\n' "$cmd" | sed -E "s/'[^']*'/''/g; s/\"[^\"]*\"/\"\"/g; s/.*(&&|\|\||;|\|)//")"
  last="$(trim "$last")"
  [[ "$last" =~ $LISTING_RE ]] || continue
  if [[ "$last" == kubectl* ]]; then
    kubectl_names_object "$last"
    if ((named)); then continue; fi
  fi
  finding ready-listing SKILL.md "$(trim "$cmd"): ends in a listing, which exits 0 with no rows; end it in grep -q on the expected row"
done < <(ready_commands "$dir/SKILL.md")

image_kinds="$(section_lines "$dir/SKILL.md" Capture fenced |
  { grep -viE '(:|\|)[[:space:]]*none[[:space:]]*\|?[[:space:]]*$' || true; } |
  { grep -oiwE 'screenshots?|videos?' || true; } |
  tr '[:upper:]' '[:lower:]' | sed 's/s$//' | LC_ALL=C sort -u | awk 'NR > 1 { printf ", " } { printf "%s", $0 }')"
# shellcheck disable=SC2016 # the backticks are the Markdown code-span delimiter, not a substitution
HAND_OFF='The driving tool'\''s `## Mask`.'
mask_body() { section_lines "$1" Mask | sed 's/[[:space:]]*$//' | { grep -v '^[[:space:]]*$' || true; }; }
resolve_mask_target() {
  local p real file="" masks=0 body=""
  target="" target_file="" unreadable=""
  # shellcheck disable=SC2016 # the backticks are the Markdown code-span delimiter, not a substitution
  p="$(unfenced "$dir/SKILL.md" | awk '/^Driving tool:/ { on = 1 } on && !NF { exit } on' |
    { grep -oE '`[^`]+`' || true; } | tr -d '`' | { grep -E '^[^/[:space:]][^[:space:]]*\.md$' || true; } | sed -n 1p)"
  if [[ -z "$p" ]]; then
    unreadable="the Driving tool line names no .md path"
    return
  fi
  target="$p"
  real="$(cd "$root/$(dirname "$p")" 2>/dev/null && pwd -P)" || real=""
  if [[ -n "$real" && -f "$real/$(basename "$p")" ]]; then
    file="$real/$(basename "$p")"
    masks="$(h2s "$file" | { grep -cx 'Mask' || true; })"
    body="$(mask_body "$file")"
  fi
  if [[ "/$p/" == */../* || -L "$root/$p" || (-n "$real" && "$real" != "$root_real" && "$real" != "$root_real"/*) ]]; then
    unreadable="$p leaves the project root"
  elif [[ -z "$file" ]]; then
    unreadable="$p does not exist"
  elif [[ "$masks" == 0 ]]; then
    unreadable="$p has no ## Mask"
  elif [[ "$body" == "$HAND_OFF" ]]; then
    unreadable="$p hands off again"
  else
    target_file="$file"
  fi
}
if [[ -n "$image_kinds" ]]; then
  mask_file="$dir/SKILL.md" mask_where=""
  hub_mask="$(mask_body "$dir/SKILL.md")"
  if [[ "$hub_mask" == "$HAND_OFF" ]]; then
    resolve_mask_target
    mask_file="$target_file" mask_where=" in $target"
  fi
  if [[ -z "$mask_file" ]]; then
    finding mask-missing SKILL.md "## Mask hands off to a target that cannot be read: $unreadable"
  else
    mask_lines="$(section_lines "$mask_file" Mask |
      { grep -cE '^[[:space:]]*(-[[:space:]]+[^|]*[^|[:space:]][^|]*\|[[:space:]]*[^[:space:]]|none:[[:space:]]*[^[:space:]])' || true; })"
    [[ "$mask_lines" != 0 ]] || finding mask-missing SKILL.md "## Capture records $image_kinds with no ## Mask line$mask_where"
  fi
fi

launch_lines="$(section_lines "$dir/SKILL.md" Launch)"
grep -qiE '^[[:space:]]*side by side:[[:space:]]*(yes([^[:alnum:]]|$)|no:[[:space:]]*[^[:space:]])' <<<"$launch_lines" ||
  finding launch-model SKILL.md "## Launch has no 'Side by side: yes' or 'Side by side: no: <reason>' line"
data_lines="$(grep -iE '^[[:space:]]*data:[[:space:]]*[^[:space:]]' <<<"$launch_lines" || true)"
if [[ -z "$data_lines" ]] || ! grep -qviE '^[[:space:]]*data:[[:space:]]*none:?[[:space:]]*$' <<<"$data_lines"; then
  finding launch-model SKILL.md "## Launch has no 'Data: <how a run starts from empty data>' or 'Data: none: <reason>' line"
fi

exit 0
