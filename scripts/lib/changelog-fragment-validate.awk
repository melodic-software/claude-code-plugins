function emit(code, msg) { printf "%d\t%s\t%s\n", ck, code, msg }
function finish(   i, q, c, rest, nprob) {
  if (ck == "") return
  if (err == "" && !closed) err = "front matter is not closed with ---"
  if (err == "" && bump !~ /^(major|minor|patch|none)$/) err = "bump must be major, minor, patch or none, not \"" bump "\""
  if (err != "") { emit("m", "FRAGMENT FRONT MATTER: " cpath ": " err "."); return }
  if (bump == "none") {
    if (!nonblank) emit("m", "FRAGMENT BODY: " cpath " has bump: none and no line saying why no release is needed.")
    else emit("p", "")
    return
  }
  nprob = probs
  if (sections == 0) prob[++nprob] = "no ### section"
  for (i = 1; i <= sections; i++) if (!(order[i] in filled)) prob[++nprob] = "section \"### " order[i] "\" is empty"
  rest = all
  while ((q = index(rest, "<!--")) > 0) {
    rest = substr(rest, q + 4)
    if ((c = index(rest, "-->")) == 0) { prob[++nprob] = "<!-- is never closed with -->, so it hides every CHANGELOG line after it, even from inside a code span"; break }
    rest = substr(rest, c + 3)
  }
  if (nprob) {
    for (i = 1; i <= nprob; i++) emit("m", "FRAGMENT BODY: " cpath ": " prob[i] ".")
    return
  }
  emit("p", "")
  for (i = 1; i <= ndash; i++) emit("e", "FRAGMENT EM DASH: " cpath ": " dash[i])
}
BEGIN { n = split(known, kn, " "); for (i = 1; i <= n; i++) ok[kn[i]] = 1; ck = "" }
FNR == 1 {
  finish()
  ck = k; cpath = FILENAME
  st = "fm"; err = ""; bump = ""; closed = 0; nonblank = 0; cur = ""; all = ""
  sections = 0; probs = 0; ndash = 0
  split("", seen); split("", order); split("", filled); split("", prob); split("", dash)
}
{ sub(/\r$/, "") }
st == "skip" { next }
st == "fm" {
  if (FNR == 1) {
    if ($0 != "---") { err = "front matter must open with --- on line 1"; st = "skip" }
    next
  }
  if ($0 == "---") { closed = 1; st = "body"; next }
  if ($0 ~ /^[ \t]*$/) next
  if ($0 ~ /^bump:/) {
    if (bump != "") { err = "front matter sets bump twice"; st = "skip"; next }
    bump = $0; sub(/^bump:[ \t]*/, "", bump); sub(/[ \t]+$/, "", bump)
    next
  }
  err = "front matter has a key other than bump: " $0; st = "skip"
  next
}
{
  if ($0 ~ /[^[:space:]]/) nonblank = 1
  if (index($0, "\342\200\224")) dash[++ndash] = $0
  all = all $0 "\n"
  if ($0 ~ /^###[ \t]/) {
    cur = $0; sub(/^###[ \t]+/, "", cur); sub(/[ \t]+$/, "", cur)
    if (!(cur in ok)) prob[++probs] = "unknown section \"### " cur "\" (use " known ")"
    if (!(cur in seen)) order[++sections] = cur
    seen[cur] = 1
  } else if ($0 ~ /^##?[ \t]/) {
    prob[++probs] = "a # or ## heading would break the CHANGELOG structure: " $0
  } else if ($0 ~ /[^ \t]/) {
    if (cur == "") prob[++probs] = "text before the first ### section: " $0
    else filled[cur] = 1
  }
}
END { finish() }
