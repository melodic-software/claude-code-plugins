function joins_word(ch, folded) {
  return folded ? (ch ~ /[a-z0-9_-]/) : (ch ~ /[A-Za-z0-9_]/)
}

function term_end(hay, t, from, folded,    pos, off, len, next1) {
  off = from
  while ((pos = index(substr(hay, off + 1), t)) > 0) {
    pos += off
    len = length(t)
    next1 = substr(hay, pos + len, 1)
    if (folded && next1 == "s" && !joins_word(substr(hay, pos + len + 1, 1), 1)) { len++; next1 = substr(hay, pos + len, 1) }
    off = pos + len - 1
    if ((pos > 1 && joins_word(substr(hay, pos - 1, 1), folded)) || joins_word(next1, folded)) continue
    term_start = pos
    return off
  }
  return 0
}

function has_term(hay, t) {
  return term_end(hay, t, 0, 1) > 0
}

function defines_term(hay, t,    e) {
  e = 0
  while ((e = term_end(hay, t, e, 1)) > 0) {
    if (substr(hay, 1, term_start - 1) ~ /^[^ -~]*[ \t]*((\*\*|__)?context(\*\*|__)?:)?[ \t]*(([-*+]|[0-9]+[.)])[ \t]+)?[`*_"]*((a|an|the|[a-z0-9_-]+'s)[ \t]+)?$/) return 1
    if (substr(hay, e + 1) ~ /^[`*_"]*[ \t]*(:|(is|are|means)[ \t]|,[ \t]+(a|an|the)[ \t]|\([ \t]*("|(a|an|the)[ \t]))/) return 1
  }
  return 0
}

function add_term(t) {
  gsub(/^[ \t]+|[ \t]+$/, "", t)
  if (t == "" || (t in seen_term)) return
  seen_term[t] = 1
  n_terms++
  term[n_terms] = t
}

function extract_ctx_terms(line,    s, idx, left, right, t, nw, tw, low) {
  s = line
  sub(/^[ \t]*(([-*+]|[0-9]+[.)])[ \t]+)?/, "", s)
  if (s == "") return
  idx = index(s, ":")
  if (idx > 1) {
    left = substr(s, 1, idx - 1)
    right = substr(s, idx + 1)
    sub(/^[`*_]+/, "", right)
    if (right ~ /^[ \t]*[^ \t]/ && left !~ /[()\[\]\/.]/) {
      t = left
      gsub(/[`*_"]/, "", t)
      gsub(/^[ \t]+|[ \t]+$/, "", t)
      t = tolower(t)
      nw = split(t, tw, /[ \t]+/)
      if (nw >= 1 && nw <= 4 && length(t) >= 3 &&
        t !~ /^[qcfsp][0-9]+$/ && t !~ /^q[0-9]+\.s[0-9]+$/ &&
        t !~ /^(the|a|an|this|that|these|those|your|our|my|today|if|when|after|before|how|what|why|where|who)[ \t]/ &&
        !label_word(t)) {
        add_term(t)
      }
    }
  }
  low = tolower(s)
  if (match(low, /^[a-z][a-z0-9_-]*( [a-z][a-z0-9_-]*){0,2}[ \t]+means[ \t]+/)) {
    t = substr(low, 1, RLENGTH)
    sub(/[ \t]+means[ \t]+$/, "", t)
    sub(/^(a|an|the)[ \t]+/, "", t)
    if (length(t) >= 3 && t !~ /^(it|this|that|which|what|here|there|one|each|every|both|none|all|some|any|nothing|something)$/) {
      add_term(t)
    }
  }
  if (match(low, /^(a|an)[ \t]+[a-z][a-z0-9_-]*( [a-z][a-z0-9_-]*){0,2}[ \t]+is[ \t]+/)) {
    t = substr(low, 1, RLENGTH)
    sub(/^(a|an)[ \t]+/, "", t)
    sub(/[ \t]+is[ \t]+$/, "", t)
    if (length(t) >= 4 && !generic_noun(t)) add_term(t)
  }
  extract_midline_terms(low)
}

function label_word(t) {
  return t ~ /^(gap|note|example|today|upstream|current|problem|context|basis|why|gains|costs|evidence|flips if|origin|source|alternatives|my recommendation|recommendation|withheld|discovery|no recommendation|your answer settles|checked against|departs from|commits you to|scope check|wayfind|open|later|term|summary|result|warning|caveat|tradeoff|trade-off|status|default|option|answer)$/
}

function generic_noun(t) {
  return t ~ /^(question|answer|decision|round|change|file|line|user|fact|option|choice|reason|reply|check|test|tool|rule|step|list|group|value|name|item|case|part|way|time|day|run|job|log|gap|bug|fix|issue|retry|store|queue|event|report|sender|receiver|reader|limit|window|error|alert|delay|burst|count|table|header|block|label|field|row|code|term|link|path|url|page|card|lane|mode|plan|spec|brief|task|work|note|doc|draft|scope|goal|bar|set)$/
}

function extract_midline_terms(low,    rest, pre, m, t, nw, tw, k, ok) {
  rest = low
  while (match(rest, /(^|[^a-z0-9_'-])(a|an|the|[a-z0-9_-]+'s)[ \t]+(`[^`]+`|[a-z][a-z0-9_-]*( [a-z][a-z0-9_-]*){0,2})([ \t]+is[ \t]+(a|an|the)|[ \t]*\([ \t]*(a|an|the)|,[ \t]+(a|an))[ \t]/)) {
    pre = substr(rest, 1, RSTART)
    m = substr(rest, RSTART, RLENGTH)
    rest = substr(rest, RSTART + RLENGTH)
    if (m ~ /,[ \t]+(a|an)[ \t]$/ && pre ~ /(^|[^a-z])(for|in|on|at|with|without|after|before|under|from|by|to|during|into|over)[^a-z]*$/) continue
    sub(/^[^a-z0-9_`]*/, "", m)
    sub(/^(a|an|the|[a-z0-9_-]+'s)[ \t]+/, "", m)
    sub(/([ \t]+is[ \t]+(a|an|the)|[ \t]*\([ \t]*(a|an|the)|,[ \t]+(a|an))[ \t]$/, "", m)
    t = m
    gsub(/`/, "", t)
    gsub(/^[ \t]+|[ \t]+$/, "", t)
    nw = split(t, tw, /[ \t]+/)
    if (nw < 1 || length(t) < 4) continue
    ok = (m ~ /^`/) || (!generic_noun(stem_word(tw[nw])) && !label_word(tw[nw]))
    for (k = 1; ok && k <= nw; k++) if (tw[k] in stop) ok = 0
    if (ok) add_term(t)
  }
}
