BEGIN {
  m["jan"]="01"; m["january"]="01"
  m["feb"]="02"; m["february"]="02"
  m["mar"]="03"; m["march"]="03"
  m["apr"]="04"; m["april"]="04"
  m["may"]="05"
  m["jun"]="06"; m["june"]="06"
  m["jul"]="07"; m["july"]="07"
  m["aug"]="08"; m["august"]="08"
  m["sep"]="09"; m["sept"]="09"; m["september"]="09"
  m["oct"]="10"; m["october"]="10"
  m["nov"]="11"; m["november"]="11"
  m["dec"]="12"; m["december"]="12"
  name = "(january|february|march|april|may|june|july|august|september|october|november|december|jan|feb|mar|apr|jun|jul|aug|sept|sep|oct|nov|dec)[.]?[[:space:]]+"
  best = ""
}
function consider(d,   y, mo, da) {
  y = substr(d, 1, 4) + 0
  mo = substr(d, 6, 2) + 0
  da = substr(d, 9, 2) + 0
  if (y < 2020 || mo < 1 || mo > 12 || da < 1 || da > 31) return
  if (d <= maxd && d > best) best = d
}
function scan(s, re, mpos,   tok, p) {
  while (match(s, re)) {
    tok = substr(s, RSTART, RLENGTH)
    s = substr(s, RSTART + RLENGTH)
    gsub(/[.,]/, "", tok)
    if (split(tok, p, /[[:space:]]+/) == 3 && (p[mpos] in m)) {
      consider(sprintf("%04d-%s-%02d", p[3] + 0, m[p[mpos]], p[3 - mpos] + 0))
    }
  }
}
{
  s = $0
  off = 0
  while (match(s, /[0-9]{4}-[0-9]{2}-[0-9]{2}/)) {
    abs = off + RSTART
    prev = abs > 1 ? substr($0, abs - 1, 1) : ""
    rest = substr($0, abs + RLENGTH)
    if (prev !~ /[A-Za-z0-9_-]/ && !(prev == "(" && rest ~ /^\)[ \t]*\|/)) {
      consider(substr(s, RSTART, RLENGTH))
    }
    off += RSTART + RLENGTH - 1
    s = substr(s, RSTART + RLENGTH)
  }
  scan(tolower($0), name "[0-9]{1,2},?[[:space:]]+[0-9]{4}", 1)
  scan(tolower($0), "[0-9]{1,2}[[:space:]]+" name "[0-9]{4}", 2)
}
END { if (best != "") print best }
