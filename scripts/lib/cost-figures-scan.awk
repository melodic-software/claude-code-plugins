function figure(t) {
  if (t !~ /[0-9]/) return 0
  if (t !~ /[$€£%]|percent|usd|eur|gbp|dollar|cent|price|pricing|cheaper/) return 0
  gsub(/`[^`]*`/, "", t)
  if (t ~ money || t ~ amount) return 1
  if (t ~ /%|percent/ && (t ~ pct1 || t ~ pct2 || t ~ pct3 || t ~ pct4)) return 1
  if (t ~ /price|pricing/ && t ~ multiple) return 1
  if (t ~ /cheaper/ && t ~ cheaper) return 1
  return 0
}
function rate(t) {
  gsub(/`[^`]*`/, "", t)
  return t ~ multiple || t ~ rate1 || t ~ rate2 || t ~ rate3
}
function flush(   t) {
  if (buf == "") return
  t = tolower(buf)
  if (skill) {
    if (!s_lpe && index(t, "list-price estimate") > 0) s_lpe = 1
    if (!s_date && t ~ /[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]/) s_date = 1
    if (!s_ver && t ~ /[0-9]+\.[0-9]+\.[0-9]+/) s_ver = 1
    if (!s_recheck && t ~ /re-?check/) s_recheck = 1
  }
  if (figure(t)) {
    if (rate(t)) print file "\t" start
    else held = held file "\t" start "\n"
  }
  buf = ""
}
function close_section() {
  flush()
  if (held != "" && !(skill && s_lpe && s_date && s_ver && s_recheck)) printf "%s", held
  held = ""; s_lpe = 0; s_date = 0; s_ver = 0; s_recheck = 0
}
function close_file() { close_section(); fence = 0 }
BEGIN {
  n = "[0-9]+(\\.[0-9]+)?"
  about = "(about |up to |roughly |around |nearly |almost |~)?"
  money = "(^|[^a-z0-9_$\\\\])(\\$|€|£)[0-9]"
  amount = "[0-9] ?(usd|eur|gbp|dollars?|cents?)([^a-z]|$)"
  multiple = n " ?(x|×|times) (the )?([a-z0-9.]+ )?(price|pricing)([^a-z]|$)"
  pct1 = n " ?(%|percent) (cheaper|less expensive|lower (cost|price|spend|bill)|savings?|discount|off (the )?(price|bill|list))"
  pct2 = "((save|saves|saved|saving|savings)|cut(s|ting)?|reduc(e|es|ed|ing|tion)|lower(s|ed|ing)?|drop(s|ped)?) (the |your )?(input |output |token |api |model )?(costs?|spend(ing)?|bills?|prices?)( by| of)? " about n " ?(%|percent)"
  pct3 = "(costs?|prices?|spend(ing)?|bills?) (fall|falls|fell|drop|drops|dropped|goes down|went down|shrinks?) (by )?" about n " ?(%|percent)"
  pct4 = "((save|saves|saved|saving|savings) " about n " ?(%|percent) (of|on|in) (the |your )?(costs?|spend(ing)?|bills?|prices?)|costs? " about n " ?(%|percent) less)"
  cheaper = n " ?(x|×|times) cheaper"
  per = " ?(/|per) ?(1m|m|mtok|million|1k|k|thousand)([^a-z]|$)"
  rate1 = "(\\$|€|£)" n per
  rate2 = n " ?(usd|eur|gbp|dollars?|cents?)" per
  rate3 = "(\\$|€|£)" n "[a-z ]* per (1m |1k |million |thousand )?((input|output|cached?|cache[- ]read|cache[- ]write) )?tokens?"
}
FNR == 1 {
  close_file(); file = FILENAME
  skill = file ~ /^plugins\/[^\/]+\/skills\//
}
/^[ \t]*(```|~~~)/ {
  s = $0; sub(/^[ \t]*/, "", s); c = substr(s, 1, 1); k = 0
  while (substr(s, k + 1, 1) == c) k++
  if (!fence) { flush(); fence = 1; fch = c; flen = k }
  else if (c == fch && k >= flen && substr(s, k + 1) ~ /^[ \t]*$/) fence = 0
  next
}
fence { next }
/^[ \t]*$/ { flush(); next }
/^[ \t]*#+([ \t]|$)/ { close_section(); buf = $0; start = FNR; flush(); next }
/^[ \t]*[|]/ { flush(); buf = $0; start = FNR; flush(); next }
/^[ \t]*([-*+]|[0-9]+[.)])[ \t]/ { flush() }
{ if (buf == "") start = FNR; buf = buf " " $0 }
END { close_file() }
