indented_fence($0) { next }
in_fence { next }
NR >= lo && NR <= hi { next }
/^[[:space:]]*-[[:space:]]+[Ss][0-9]+[[:space:]]*[|]/ { print NR }
