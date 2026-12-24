# shellcheck shell=bash
# shellcheck disable=SC2034,SC2016 # false-positive: read by the sourcing script; $s and $i are jq variables
JQ_PRINTABLE='def printable: . as $s | [range(0; length; 500) as $i | $s[$i:$i + 500] | gsub("[\\p{Cc}\\p{Cf}]"; "?")] | add // "";
'
