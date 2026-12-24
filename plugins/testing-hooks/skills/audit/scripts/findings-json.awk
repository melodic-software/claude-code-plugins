# GENERATED from plugins/testing/skills/audit/scripts/findings-json.awk by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
function jstr(s,    out, i, n, c, code) {
  out = "\""
  n = length(s)
  for (i = 1; i <= n; i++) {
    c = substr(s, i, 1)
    if (c == "\\") out = out "\\\\"
    else if (c == "\"") out = out "\\\""
    else if (c == "\n") out = out "\\n"
    else if (c == "\r") out = out "\\r"
    else if (c == "\t") out = out "\\t"
    else {
      code = ord[c]
      if (code != "" && code < 32) out = out sprintf("\\u%04x", code)
      else out = out c
    }
  }
  return out "\""
}
BEGIN {
  for (i = 1; i < 32; i++) ord[sprintf("%c", i)] = i
  nf = 0; nr = 0
  c_gate = 0; c_adv = 0; c_ro = 0
}
{
  if ($2 == "") next
  nf++
  f_s[nf] = $1; f_r[nf] = $2; f_sl[nf] = $3; f_p[nf] = $4
  f_ln[nf] = $5 + 0; f_m[nf] = $6; f_t[nf] = $7; f_a[nf] = $8
  if ($1 == "gating") c_gate++
  else if ($1 == "advisory") c_adv++
  else c_ro++
  rk = $2 SUBSEP $1
  if (!(rk in r_idx)) {
    r_idx[rk] = ++nr
    r_id[nr] = $2; r_slug[nr] = $3; r_sev[nr] = $1; r_tier[nr] = $7; r_cnt[nr] = 0
  }
  r_cnt[r_idx[rk]]++
}
END {
  printf "{\"root\":%s,\"counts\":{\"gating\":%d,\"advisory\":%d,\"report-only\":%d,\"total\":%d},\"rules\":[",
    jstr(root), c_gate, c_adv, c_ro, nf
  for (i = 1; i <= nr; i++) {
    if (i > 1) printf ","
    printf "{\"rule\":%s,\"slug\":%s,\"severity\":%s,\"tier\":%s,\"count\":%d}",
      jstr(r_id[i]), jstr(r_slug[i]), jstr(r_sev[i]), jstr(r_tier[i]), r_cnt[i]
  }
  printf "],\"findings\":["
  for (i = 1; i <= nf; i++) {
    if (i > 1) printf ","
    printf "{\"severity\":%s,\"rule\":%s,\"slug\":%s,\"path\":%s,\"line\":%d,\"message\":%s,\"tier\":%s,\"action\":%s}",
      jstr(f_s[i]), jstr(f_r[i]), jstr(f_sl[i]), jstr(f_p[i]),
      f_ln[i], jstr(f_m[i]), jstr(f_t[i]), jstr(f_a[i])
  }
  printf "],\"coverage\":{\"examined\":%d,\"enumerated\":%d,\"blocks\":%d,\"exempted\":%d,\"unreadable\":%d,\"walk_errors\":%d}}\n",
    examined + 0, enumerated + 0, blocks + 0, exempted + 0, unreadable + 0, walk_errors + 0
}
