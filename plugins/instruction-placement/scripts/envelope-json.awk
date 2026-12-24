function esc(s,   out, i, c) {
  out = ""
  for (i = 1; i <= length(s); i++) {
    c = substr(s, i, 1)
    if (c == "\\") out = out "\\\\"
    else if (c == "\"") out = out "\\\""
    else if (c < " ") out = out " "
    else out = out c
  }
  return "\"" out "\""
}
function str_array(csv,   parts, n, i, out) {
  n = split(csv, parts, ",")
  out = ""
  for (i = 1; i <= n; i++) if (parts[i] != "") out = out (out == "" ? "" : ",") esc(parts[i])
  return "[" out "]"
}
function candidate(id, dim, summary, path, line, evidence, conf, metrics) {
  cand[++ncand] = "{\"id\":" esc(id) ",\"dimension\":\"" dim "\",\"summary\":" esc(summary) \
    ",\"locations\":[{\"path\":" esc(path) (line ? ",\"line\":" line : "") "}]" \
    ",\"evidence\":" esc(evidence) ",\"rung\":3,\"confidence\":\"" conf "\"" \
    ",\"metrics\":{" metrics "},\"size_hint\":\"S\",\"human_gated\":true}"
}
$1 == "FILE" { tier[$2] = $3 }
$1 == "RULE" { scope[$2] = $3; if ($3 == "unscoped") unscoped[++nrules] = $2 }
$1 == "SECTION" { k = $2 SUBSEP $3; sec[++nsec] = k; spath[k] = $2; sstart[k] = $3; send[k] = $4; slevel[k] = $5; shead[k] = $6 }
$1 == "SIGNAL" { k = $2 SUBSEP $3; hits[k] = $4; marks[k] = $5 }
$1 == "HINT" {
  k = $2 SUBSEP $3
  hints[k] = hints[k] (hints[k] == "" ? "" : ",") "{\"kind\":" esc($4) ",\"value\":" esc($5) "}"
  hintvals[k] = hintvals[k] (hintvals[k] == "" ? "" : ", ") $5
}
END {
  for (i = 1; i <= nrules; i++) {
    p = unscoped[i]
    if (!(p in tier)) continue
    candidate("unscoped-rule:" p, "unscoped-rule", "Rule " p " has no paths: glob, so it loads in every session",
      p, 0, p " has no paths: frontmatter, so Claude Code loads it at session start like CLAUDE.md",
      "medium-low", "\"tier\":" esc(tier[p]))
  }
  for (i = 1; i <= nsec; i++) {
    k = sec[i]; p = spath[k]
    if (!(k in hits)) continue
    hinted = (k in hints)
    range = "lines " sstart[k] "-" send[k]
    metrics = "\"tier\":" esc(tier[p]) ",\"start\":" sstart[k] ",\"end\":" send[k] \
      ",\"level\":" slevel[k] ",\"heading\":" esc(shead[k]) \
      ",\"normative_hits\":" hits[k] ",\"markers\":" str_array(marks[k]) \
      ",\"hints\":[" hints[k] "]"
    if (tier[p] == "core" && scope[p] != "scoped" && hinted)
      candidate("demote-section:" p ":" sstart[k], "demote-section",
        "Section \"" shead[k] "\" in " p " names a narrower scope than the file that carries it",
        p, sstart[k],
        "section \"" shead[k] "\" (" range ") of instruction file " p " has " hits[k] \
          " normative marker hit(s) (" marks[k] ") and literally names a narrower scope: " hintvals[k],
        "low", metrics)
    else if (tier[p] != "core")
      candidate("promote-section:" p ":" sstart[k], "promote-section",
        "Section \"" shead[k] "\" in " p " states a convention Claude Code never loads",
        p, sstart[k],
        "section \"" shead[k] "\" (" range ") of " tier[p] " documentation " p \
          ", which Claude Code does not load, has " hits[k] " normative marker hit(s) (" marks[k] ")",
        "low", metrics)
  }
  gaps = ""; ngaps = 0
  while ((getline line < gapfile) > 0) {
    split(line, g, "\t")
    gaps = gaps (ngaps++ ? "," : "") "{\"code\":\"" g[1] "\",\"surface\":" esc(g[2]) ",\"detail\":" esc(g[3]) "}"
  }
  status = ngaps == 0 ? "ok" : (nfiles == 0 ? "gap" : "partial")
  printf "{\"schema_version\":\"candidate-handoff/v1\",\"producer\":{\"plugin\":\"instruction-placement\",\"skill\":\"audit\",\"script\":\"scripts/detect.sh\"}"
  printf ",\"repo\":%s,\"status\":\"%s\",\"elapsed_ms\":%d,\"candidates\":[", esc(repo), status, elapsed
  for (i = 1; i <= ncand; i++) printf "%s%s", (i > 1 ? "," : ""), cand[i]
  printf "],\"gaps\":[%s]}\n", gaps
}
