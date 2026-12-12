#!/usr/bin/env bash
set -euo pipefail

RUNNER_TEMP="${RUNNER_TEMP:?RUNNER_TEMP is required}"
dir="${1:-/tmp/ci-workflows-at-pin}"
mkdir -p "$dir"
for old in "$dir"/*; do
  [[ -e "$old" ]] || continue
  pin=${old##*/}
  new=$(mktemp -d "$RUNNER_TEMP/pin-XXXXXX")
  if [[ $pin =~ ^[0-9a-f]{40}$ ]] && [[ -e "$old/ready" ]] && git -C "$new" init -q &&
    git -C "$new" -c transfer.fsckObjects=true fetch -q --depth 1 --no-tags "file://$old" "$pin" &&
    [[ "$(git -C "$new" rev-parse --verify -q "$pin^{commit}")" = "$pin" ]]; then
    touch "$new/ready"
    touch -r "$old" "$new"
    rm -rf "${old:?}"
    mv "$new" "$old"
  else
    echo "::notice::dropped restored pin $pin: it did not rebuild from checked objects"
    rm -rf "${old:?}" "${new:?}"
  fi
done
find "$dir" -mindepth 1 -maxdepth 1 -printf '%f\n' | sort >"$RUNNER_TEMP/pins-restored.txt"
