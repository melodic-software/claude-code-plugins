# shellcheck shell=bash
# shellcheck disable=SC2034 # false-positive: the sourcing gates read fence_awk

fence_awk='
  function track_fence(line,    run) {
    run = substr(line, RSTART, RLENGTH)
    sub(/^[^`~]*/, "", run)
    fence_info = substr(line, RSTART + RLENGTH)
    fence_opened = !in_fence
    if (fence_opened) {
      in_fence = 1
      fence_ch = substr(run, 1, 1)
      fence_len = length(run)
    } else if (substr(run, 1, 1) == fence_ch && length(run) >= fence_len && fence_info ~ /^[ \t]*$/) in_fence = 0
    return 1
  }
  function indented_fence(line) {
    return match(line, /^[ \t]*(```+|~~~+)/) ? track_fence(line) : 0
  }
  function quoted_fence(line) {
    return match(line, /^([ \t]*>)*[ \t]*(([-*+]|[0-9]+[.)])[ \t]+)?(```+|~~~+)/) ? track_fence(line) : 0
  }
'
