# shellcheck shell=bash
# shellcheck disable=SC2034 # false-positive: the sourcing gates read fence_awk

fence_awk="$(<"${BASH_SOURCE[0]%/*}/fence.awk")"
