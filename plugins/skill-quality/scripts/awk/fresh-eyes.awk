BEGIN { fe_blank = 1; cm_in_comment = 0 }
function fe_depth_of(s,   d) {
  d = 0
  while (match(s, /^ ? ? ?> ?/)) { d++; s = substr(s, RSTART + RLENGTH) }
  return d
}
{ sub(/\r$/, "") }
NR == 1 && /^---[ \t]*$/ { fe_fm = 1; next }
fe_fm {
  if (/^---[ \t]*$/) {
    fe_fm = 0
    fe_fence = 0; fe_open_pre = 0; fe_icode = 0; fe_blank = 1; cm_in_comment = 0
  }
  next
}
{
  fe_raw = $0
  if (fe_fence && fe_open_pre) {
    if (fe_open_bq) {
      if (fe_depth_of(fe_raw) < fe_open_depth) { fe_fence = 0; fe_open_pre = 0 }
    } else {
      fe_ind = 0
      while (substr(fe_raw, fe_ind + 1, 1) == " ") fe_ind++
      if (fe_raw !~ /^[ \t]*$/ && fe_ind < fe_open_ind) { fe_fence = 0; fe_open_pre = 0 }
    }
  }
  if (!fe_fence || fe_open_pre) {
    do {
      fe_pre = $0
      sub(/^ ? ? ?> ?/, "", $0)
      sub(/^ ? ? ?([-*+]|[0-9][0-9]?[0-9]?[0-9]?[0-9]?[0-9]?[0-9]?[0-9]?[0-9]?[.)])[ \t]+/, "", $0)
    } while ($0 != fe_pre)
  }
  fe_stripped = ($0 != fe_raw)
  fe_bq_depth = fe_depth_of(fe_raw)
  fe_strip_len = length(fe_raw) - length($0)
}
/^ ? ? ?(```+|~~~+)/ {
  fe_run = $0
  sub(/^ */, "", fe_run)
  fe_char = substr(fe_run, 1, 1)
  fe_len = 0
  while (substr(fe_run, fe_len + 1, 1) == fe_char) fe_len++
  fe_info = substr(fe_run, fe_len + 1)
  fe_icode = 0; fe_blank = 0
  if (fe_fence) {
    if (fe_char == fe_open_char && fe_len >= fe_open_len \
        && fe_info ~ /^[ \t]*$/) fe_fence = 0
    next
  }
  if (!(fe_char == "`" && index(fe_info, "`"))) {
    fe_fence = 1; fe_open_char = fe_char; fe_open_len = fe_len; fe_open_pre = fe_stripped; fe_open_depth = fe_bq_depth
    fe_open_bq = (fe_bq_depth > 0); fe_open_ind = fe_strip_len
    next
  }
}
fe_fence { next }
{
  line = $0
  if (line ~ /^[ \t]*$/) fe_blank = 1
  else {
    fe_ind2 = 0
    if (line ~ /^\t/) fe_ind2 = 4
    else while (substr(line, fe_ind2 + 1, 1) == " ") fe_ind2++
    fe_icode = (fe_ind2 >= 4 && (fe_icode || fe_blank))
    fe_blank = 0
  }
  fe_bt_ambig = (index(line, "`") > 0)
  fe_esc_ambig = (index(line, "\\<") > 0) # portability-ok: index() for literal backslash+less-than, not a GNU grep word boundary
  fe_line_ambig = (fe_icode || fe_bt_ambig || fe_esc_ambig)
  dir_rest = line
  while (match(dir_rest, /<!--[ \t]*fresh-eyes-exempt([ \t]|:|-->)/)) {
    dir_one = substr(dir_rest, RSTART)
    dir_rest = substr(dir_rest, RSTART + RLENGTH)
    dir_end = index(dir_one, "-->")
    if (dir_end) dir_one = substr(dir_one, 1, dir_end + 2)
    dir_n++
    d[dir_n] = NR
    damb[dir_n] = fe_line_ambig
    if (dir_one ~ /<!--[ \t]*fresh-eyes-exempt:[ \t]*(deterministic-gate|external-input|deferred)[ \t]+--[ \t]+[^ \t].*-->/) {
      dt[dir_n] = "valid"
    } else if (dir_one ~ /<!--[ \t]*fresh-eyes-exempt:[ \t]*(deterministic-gate|external-input|deferred)[ \t]*(--[ \t]*)?-->/) {
      dt[dir_n] = "noreason"
    } else {
      dt[dir_n] = "malformed"
    }
  }
  if (cm_in_comment) {
    cm_e = index(line, "-->")
    if (cm_e) {
      line = substr(line, cm_e + 3)
      cm_in_comment = 0
    } else {
      line = ""
    }
  }
  cm_keep = ""
  while ((cm_p = index(line, "<!--")) > 0) {
    cm_keep = cm_keep substr(line, 1, cm_p - 1) " "
    line = substr(line, cm_p + 4)
    cm_e = index(line, "-->")
    if (!cm_e) {
      if (!fe_bt_ambig && !fe_esc_ambig) cm_in_comment = 1
      line = ""
      break
    }
    line = substr(line, cm_e + 3)
  }
  line = cm_keep line
  if (fe_bt_ambig || fe_esc_ambig) next
  low = tolower(line)
  if (low ~ /(^|[^a-z0-9_])fresh[- ]context([^a-z0-9_]|$)/ \
      && low ~ /(^|[^a-z0-9_])((sub-?)?agents?|workers?|advisors?|reviewers?|verifiers?|dispatch(es|ed|ing)?|delegat(e|es|ed|ing|ion|ions))([^a-z0-9_]|$)/) {
    word_n++; w[word_n] = NR
  }
  if (low ~ JR) { judge_n++; j[judge_n] = NR }
}
END {
  for (i = 1; i <= dir_n; i++) {
    if (damb[i]) continue
    if (dt[i] == "noreason") printf "DIRECTIVE_NOREASON %d\n", d[i]
    else if (dt[i] == "malformed") printf "DIRECTIVE_MALFORMED %d\n", d[i]
  }
  for (i = 1; i <= judge_n; i++) {
    hasw = 0; hasd = 0
    for (k = 1; k <= word_n; k++) if (w[k] >= j[i] - P && w[k] <= j[i] + P) hasw = 1
    for (k = 1; k <= dir_n; k++) if (dt[k] == "valid" && !damb[k] && d[k] >= j[i] - P && d[k] <= j[i] + P) hasd = 1
    if (hasw && hasd) printf "HIT_BOTH %d\n", j[i]
    else if (hasw) printf "HIT_WORDING %d\n", j[i]
    else if (hasd) printf "HIT_DIRECTIVE %d\n", j[i]
    else printf "HIT_NONE %d\n", j[i]
  }
  for (i = 1; i <= dir_n; i++) {
    if (dt[i] != "valid" || damb[i]) continue
    used = 0
    for (k = 1; k <= judge_n; k++) if (j[k] >= d[i] - P && j[k] <= d[i] + P) used = 1
    if (!used) printf "DIRECTIVE_STALE %d\n", d[i]
  }
}
