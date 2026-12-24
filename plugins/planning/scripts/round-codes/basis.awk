function has_file_line(s) {
  if (s ~ /[A-Za-z0-9_.\/-]+\.[A-Za-z][A-Za-z0-9_]*:[0-9]/) return 1
  if (s ~ /[A-Za-z0-9._-]*[A-Za-z][A-Za-z0-9._-]*\/[A-Za-z0-9._\/-]*:[0-9]/) return 1
  if (s ~ /(^|[^A-Za-z0-9_])(README|LICENSE|CHANGELOG|NOTICE|CODEOWNERS|[A-Za-z]*file):[0-9]/) return 1
  return 0
}

function has_url(s) {
  return (s ~ /https?:\/\// || s ~ /\]\([^)]+\)/)
}

function has_user_source(low) {
  return (low ~ /(^|[^a-z])you[ \t]+(said|confirmed|quoted|stated|told|asked|set|chose|gave|specified|mentioned)([^a-z]|$)/ ||
    low ~ /(^|[^a-z])your[ \t]+(answer[ \t]+to[ \t]+q[0-9]|request|reply|message|published|partner[ \t]+terms|terms|spec|prompt)([^a-z]|$)/ ||
    low ~ /(^|[^a-z])user,[ \t]*round[ \t]+[0-9]/)
}

function is_uncheckable_basis(low,    s) {
  if (low ~ /(^|[^a-z])(nothing[ \t]+relevant|nothing[ \t]+found|nothing[ \t]+there|nothing[ \t]+useful)([^a-z]|$)/) return 1
  if (low ~ /(^|[^a-z])(as[ \t]+)?(established|shown|stated|decided|noted)[ \t]+in[ \t]+q[0-9]+([ \t]+above)?([^a-z]|$)/ && !has_user_source(low)) return 1
  if (low ~ /(^|[^a-z])(see|per|from|in)[ \t]+q[0-9]+[ \t]+above([^a-z]|$)/ && !has_user_source(low)) return 1
  s = low
  sub(/^[ \t]*(verified|documented|unverified)[,;: \t-]*/, "", s)
  gsub(/^[ \t]+|[ \t.]+$/, "", s)
  if (s ~ /^(i[ \t]+)?checked$/ || s ~ /^(bare[ \t]+)?(judgment|best[ \t]+practice|convention|rule[ \t]+of[ \t]+thumb)$/) return 1
  return 0
}

function has_tool_check_with_result(low) {
  if (low !~ /(^|[^a-z])(survey([ \t]+of|,)|glob[ \t]|grep[ \t]|git[ \t]+(log|status|diff|show|grep)|read[ \t]+of|command[ \t]|search[ \t]+for|scan[ \t]+of)([^a-z]|$)/ &&
    low !~ /(^|[^a-z])(glob|grep|survey|command|search)[ \t]+(for|returned|shows|showed|found)/) return 0
  return (low ~ /(^|[^a-z])(returned|shows|showed|found|no[ \t]+commits|no[ \t]+files|no[ \t]+application|no[ \t]+matches|no[ \t]+such|0[ \t]+|empty)([^a-z]|$)/ || low ~ /`[^`]+`/)
}

function record_ctx_paths(line,    rest, tok, base) {
  rest = line
  while (match(rest, /[A-Za-z0-9_.\/-]+\.[A-Za-z][A-Za-z0-9_]*:[0-9]/)) {
    tok = substr(rest, RSTART, RLENGTH)
    sub(/:[0-9]$/, "", tok)
    tok = tolower(tok)
    if (!(tok in seen_ctx_path)) {
      seen_ctx_path[tok] = 1
      ctx_paths[++n_ctx_paths] = tok
    }
    base = tok
    sub(/^.*\//, "", base)
    if (length(base) >= 5 && !(base in seen_ctx_path)) {
      seen_ctx_path[base] = 1
      ctx_paths[++n_ctx_paths] = base
    }
    rest = substr(rest, RSTART + RLENGTH)
  }
}

function is_ctx_line_sourced(line,    low) {
  low = tolower(line)
  if (low ~ /\([ \t]*(judgment|unverified|assumption|assumed|unconfirmed|guess|unknown|tbd)[ \t]*\)[ \t.]*$/ ||
    low ~ /(^|[^a-z])(judgment|unverified)[ \t.]*$/) return -1
  if (has_file_line(line) || has_url(line) || has_user_source(low) || has_tool_check_with_result(low)) return 1
  if (low ~ /\([ \t]*(survey|glob|grep|git[ \t]+[a-z]+|read|command|tool)[ \t]*,[ \t]*this[ \t]+session[ \t]*\)[ \t.]*$/) return 1
  return 0
}

function cites_sourced_context(s,    low, rest, seg, k, i, saw_sourced, saw_unsourced) {
  low = tolower(s)
  rest = low
  saw_sourced = 0
  saw_unsourced = 0
  while (match(rest, /(^|[^a-z0-9_])(context([ \t]+(lines?|items?))?[ \t]*#?|lines?[ \t]+#?)[0-9]+(([ \t]*,[ \t]*|[ \t]+and[ \t]+)#?[0-9]+)*/)) {
    seg = substr(rest, RSTART, RLENGTH)
    rest = substr(rest, RSTART + RLENGTH)
    while (match(seg, /[0-9]+/)) {
      k = substr(seg, RSTART, RLENGTH) + 0
      seg = substr(seg, RSTART + RLENGTH)
      if (k in ctx_line_sourced) {
        if (ctx_line_sourced[k] == 1) saw_sourced = 1
        else if (ctx_line_sourced[k] == -1) saw_unsourced = 1
      }
    }
  }
  if (saw_sourced) return 1
  if (saw_unsourced) return -1
  for (i = 1; i <= n_ctx_paths; i++) {
    if (index(low, ctx_paths[i]) > 0) return 1
  }
  return 0
}

function has_checkable_basis(s,    low, cr) {
  low = tolower(s)
  if (is_uncheckable_basis(low)) return 0
  cr = cites_sourced_context(s)
  if (cr == -1) return 0
  if (cr == 1) return 1
  if (has_file_line(s) || has_url(s) || has_user_source(low) || has_tool_check_with_result(low)) return 1
  return 0
}

function states_cost(low) {
  gsub(/`[^`]*`/, "", low)
  gsub(/\([^()]*\)/, "", low)
  return low ~ /(^|[^a-z])(costs?|costly|costing|price|expensive|overhead|trade-?offs?|downsides?|drawbacks?|at the expense of|gives? up|giving up|but|though|however|slower)([^a-z]|$)/
}

function is_uncheckable_flip(body,    s) {
  s = tolower(body)
  gsub(/^[ \t]+|[ \t.]+$/, "", s)
  if (s == "") return 1
  if (s ~ /^(things|requirements|circumstances|needs|priorities|plans|it|something)[ \t]+(change|changes|differ|differs)$/) return 1
  if (s ~ /^(if[ \t]+needed|if[ \t]+required|otherwise|you[ \t]+prefer[ \t]+otherwise|you[ \t]+disagree|it[ \t]+depends|tbd|none|n\/a|unknown|unclear|maybe|later|varies|depends)$/) return 1
  return 0
}
