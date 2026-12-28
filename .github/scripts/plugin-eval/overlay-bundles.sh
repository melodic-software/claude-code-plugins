# shellcheck shell=bash

overlay_plugin_bundles() {
  local target_dir="$1" plugin_name="$2" bundle_root="$3"
  local parts="$bundle_root/scripts/plugin-bundle-parts.txt"
  local -a manifests=()
  if [[ -f "$bundle_root/scripts/plugin-bundles.txt" ]]; then
    manifests+=("$bundle_root/scripts/plugin-bundles.txt")
  fi
  if [[ -d "$bundle_root/scripts/plugin-bundles.d" ]]; then
    local f
    while IFS= read -r f; do
      [[ -f "$f" ]] && manifests+=("$f")
    done < <(
      LC_ALL=C
      shopt -s nullglob
      for f in "$bundle_root/scripts/plugin-bundles.d"/*.txt; do
        printf '%s\n' "$f"
      done
    )
  fi
  [[ ${#manifests[@]} -gt 0 ]] || return 0
  if [[ -f "$bundle_root/scripts/prepare-shared-files.sh" ]]; then sh "$bundle_root/scripts/prepare-shared-files.sh" || return 1; fi
  local canon dest sub
  while IFS=$'\t' read -r canon dest; do
    [[ -n "$canon" && -n "$dest" ]] || continue
    if [[ ! -f "$bundle_root/$canon" ]]; then
      echo "::error::missing bundled canonical $canon for $dest in $bundle_root"
      return 1
    fi
    sub="${dest#"plugins/$plugin_name/"}"
    if [[ "$sub" == */* ]]; then
      mkdir -p "$target_dir/${sub%/*}"
    fi
    cp -p "$bundle_root/$canon" "$target_dir/$sub"
  done < <(
    awk -v prefix="plugins/$plugin_name/" '
      FILENAME == ARGV[1] {
        sub(/[ \t]*#.*$/, "")
        if (NF == 2) parts[$1] = (parts[$1] ? parts[$1] "\n" : "") $2
        next
      }
      {
        sub(/[ \t]*#.*$/, "")
        if (NF != 2 || index($2, prefix) != 1) next
        print $1 "\t" $2
        if ($1 in parts) {
          n = split(parts[$1], plist, "\n")
          ddir = $2; sub(/\/[^\/]+$/, "", ddir)
          for (i = 1; i <= n; i++) {
            pbase = plist[i]; sub(/^.*\//, "", pbase)
            print plist[i] "\t" ddir "/" pbase
          }
        }
      }
    ' <(if [[ -f "$parts" ]]; then cat "$parts"; fi) "${manifests[@]}"
  )
}
