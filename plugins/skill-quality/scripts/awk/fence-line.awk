function fence_line(   mark, rest) {
  if (!match($0, /^[[:space:]]*(```+|~~~+)/)) return 0
  mark = substr($0, 1, RLENGTH)
  rest = substr($0, RLENGTH + 1)
  gsub(/[[:space:]]/, "", mark)
  if (!fence && mark ~ /^`/ && rest ~ /`/) return 0
  if (!fence) fence = mark
  else if (index(mark, fence) == 1 && rest ~ /^[[:space:]]*$/) fence = ""
  return 1
}
