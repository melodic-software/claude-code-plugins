indented_fence($0) { next }
in_fence { next }
{
  l = tolower($0)
  if (l ~ /^[[:space:]]*[-*+][[:space:]]+\[ \][[:space:]]+step[[:space:]]+[0-9.]+[[:space:]]+exit/) {
    match(l, /step[[:space:]]+[0-9.]+[[:space:]]+exit/)
    print "open\t" NR "\t" substr($0, RSTART, RLENGTH)
  } else if (!ran && l ~ /^[[:space:]]*[-*+][[:space:]]+\[x\][[:space:]]+step[[:space:]]+2[[:space:]]+exit/ && l !~ /skipped:/) {
    ran = 1
    print "ran\t" NR
  }
}
