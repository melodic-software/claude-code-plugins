function add_code(c, folded) {
  if (c == "" || c in seen_code) return
  seen_code[c] = 1
  n_codes++
  code[n_codes] = c
  fold[n_codes] = folded
}

function is_code(word,    i) {
  for (i = 1; i <= n_codes; i++) {
    if (fold[i] ? tolower(word) == code[i] : word == code[i]) return 1
  }
  return 0
}

function named(line, start, len,    before, after, rest, word) {
  before = substr(line, 1, start - 1)
  after = substr(line, start + len)
  sub(/^[`*_"]+/, "", after)
  if (match(after, /^[ \t]*(:|\(|,|[ \t]-|–|—)[ \t`*_"]*/)) {
    rest = substr(after, RLENGTH + 1)
    if (match(rest, /^[A-Za-z][A-Za-z0-9_]*/)) {
      word = substr(rest, 1, RLENGTH)
      if (after ~ /^[ \t]*,/ && tolower(word) ~ /^(and|or|but|so|then|which|that|since|because|while|as)$/) word = ""
      if (word != "" && !is_code(word)) return 1
    }
  }
  sub(/[`*_"]+$/, "", before)
  if (before ~ /[A-Za-z][^()]*\([ \t]*$/ && after ~ /^[ \t]*[),;]/) return 1
  return 0
}

function grade(line, lno,    i, hay, c, pos, off, len) {
  for (i = 1; i <= n_codes; i++) {
    c = code[i]
    if (c in used || c == block_id) continue
    hay = fold[i] ? tolower(line) : line
    off = 0
    while ((off = term_end(hay, c, off, fold[i])) > 0) {
      pos = term_start
      len = off - pos + 1
      if (substr(hay, 1, pos - 1) ~ /Q[0-9]+\.$/) continue
      if ((c ~ /^S[0-9]+$/ && substr(line, 1, pos - 1) ~ /^[^A-Za-z0-9]*$/ && substr(line, pos + len) ~ /^[`*_"]*:/) || !named(line, pos, len)) {
        bare++
        printf "bare=%d:%s\n", lno, substr(line, pos, length(c))
      }
      if (!fold[i]) continue
      used[c] = 1
      break
    }
  }
}
