NR <= lo || NR >= hi { next }
indented_fence($0) { next }
in_fence { next }
{ text = squash($0) }
/^#+[[:space:]]/ {
  section = tolower(text)
  sub(/^#+ /, "", section)
  goal_state = 0
  next
}
!titled && text ~ /^- Page title: / {
  titled = 1
  print "title\t" substr(text, 15)
  next
}
section == "goal" && goal_state < 2 {
  if (text ~ /^[-*+] /) { goal_state = 2; next }
  if (text == "") { if (goal_state == 1) { goal_state = 2 }; next }
  goal_state = 1
  print "goal\t" text
  next
}
section == "acceptance criteria" && text != "" { print "criteria\t" text }
