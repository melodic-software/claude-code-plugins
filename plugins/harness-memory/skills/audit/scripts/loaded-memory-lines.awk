BEGIN { fmcap = 20; fmbytecap = 1024 }
function emit(s) { if (s ~ /[^[:space:]]/) print s }
NR == 1 && $0 == "---" { pending = $0 "\n"; fm = 1; next }
fm == 1 {
  if ($0 == "---") { fm = 2; pending = ""; next }
  if (++fmlines <= fmcap && length(pending) + length($0) + 1 <= fmbytecap &&
      ($0 ~ /^[[:space:]]*$/ ||
       $0 ~ /^[[:space:]]*[A-Za-z_][A-Za-z0-9_-]*:/)) {
    pending = pending $0 "\n"
    next
  }
  fm = 0
  printf "%s", pending
  pending = ""
}
incomment {
  pending = pending $0 "\n"
  close_at = index($0, "-->")
  if (close_at == 0) next
  incomment = 0; pending = ""
  emit(uncomment(substr($0, close_at + 3)))
  next
}
/^[[:space:]]*```/ { fence = !fence; print; next }
fence { print; next }
/^[[:space:]]*<!--/ {
  residue = uncomment($0)
  if (incomment && residue !~ /[^[:space:]]/) pending = residue pending
  emit(residue)
  next
}
{ print }
END { printf "%s", pending }
