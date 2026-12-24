function is_skip_ok(l) {
  return l ~ /(^|[^[:alnum:]_])ok[[:space:]]+["']skip[[:space:]]/
}
function skip_message(l, q, rest, end) {
  match(l, /(^|[^[:alnum:]_])ok[[:space:]]+["']skip[[:space:]]/)
  rest = substr(l, RSTART + RLENGTH - 6)
  q = substr(rest, 1, 1)
  rest = substr(rest, 2)
  end = index(rest, q)
  return end ? substr(rest, 1, end - 1) : rest
}
{
  line = $0
  if (is_skip_ok(line))
    emit(FILENAME, FNR, skip_message(line), "skip scored as PASS via ok \"skip ...\" — fail closed or list it in " exemptions)
}
