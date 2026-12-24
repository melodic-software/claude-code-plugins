# shellcheck shell=bash
# shellcheck disable=SC2034 # false-positive: read by the sourcing script
JQ_PRINTABLE='def printable: . as $s | [range(0; length; 500) as $i | $s[$i:$i + 500] | gsub("[\\p{Cc}\\p{Cf}]"; "?")] | add // "";
'
