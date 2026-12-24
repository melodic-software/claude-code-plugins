{
  t = index($0, "\t"); b = substr($0, 1, t - 1); f = substr($0, t + 1)
  if (!(b in seen)) { seen[b] = 1; order[++nb] = b }
  S++; fence = ""; gen = 0; fm = 0; nl = 0; qopen = 0; hcopen = 0; pblank = 1; icode = 0; inlist = 0
  for (i = 1; i <= nc; i++) h[i] = 0
  while ((getline line < f) > 0) { sub(/\r$/, "", line); L[++nl] = line }
  close(f)
  if (nl && substr(L[1], 1, 3) == "\357\273\277") L[1] = substr(L[1], 4)
  if (nl && L[1] ~ /^---[ \t]*$/) {
    fm = 1
    for (ln = 2; ln <= nl; ln++) if (L[ln] ~ /^(---|\.\.\.)[ \t]*$/) { fm = ln; break }
  }
  for (ln = fm + 1; ln <= nl; ln++) {
    line = L[ln]; hcb = (line ~ /^(   |  | )?<!--/)
    if (gen) {
      if (line ~ /^[ \t]*<!-- END GENERATED:[^>]*-->[ \t]*$/) gen = 0
      continue
    }
    if (fence != "") {
      match(line, /^[ \t]*/)
      if (fbq ? line !~ /^[ \t]*>/ : (fcol && line ~ /[^ \t]/ && RLENGTH < fcol)) fence = ""
      else {
        run = substr(line, lead(line, fbq, 0) + 1); sub(/[ \t]*$/, "", run)
        t = run; gsub(substr(fence, 1, 1), "", t)
        if (t == "" && length(run) >= length(fence)) fence = ""
        continue
      }
    }
    if (hcopen) {
      if (!(t = index(line, "-->"))) continue
      hcopen = 0; hcb = 0; s = prose(substr(line, t + 3))
      for (i = 1; i <= nc; i++) h[i] += cue_hits(s, C[i])
      pblank = 0; continue
    }
    if (line ~ /^[ \t]*<!-- BEGIN GENERATED:[^>]*-->[ \t]*$/) { gen = 1; continue }
    if (line !~ /[^ \t]/) { pblank = 1; qopen = 0; continue }
    if ((pblank == 1 || icode) && !inlist && line ~ /^( *\t|    )/) { icode = 1; pblank = 0; continue }
    icode = 0
    if (line ~ /^[ \t]*([-*+]|[0-9]+[.)])([ \t]|$)/) inlist = 1
    else if (line ~ /^#/ || (pblank && line ~ /^[^ \t]/)) inlist = 0
    pb = pblank; pblank = (line ~ /^(   |  | )?(#|##|###|####|#####|######)([ \t]|$)/)
    p = lead(line, 1, 1); run = substr(line, p + 1)
    if (match(run, /^(```+|~~~+)/) && !(run ~ /^`/ && index(substr(run, RLENGTH + 1), "`"))) {
      fence = substr(run, 1, RLENGTH); t = substr(line, 1, p)
      fbq = (t ~ />/); gsub(/[ \t>]/, "", t); fcol = (t != "") ? p : 0; qopen = 0
      continue
    }
    if (line ~ /^[ \t]*>/) continue
    p = lead(line, 0, 1)
    if ((pb || substr(line, 1, p) ~ /[^ \t]/) && substr(line, p + 1) ~ /^\[[^]]+\]:[ \t]*(<[^<>]*>|[^ \t<][^ \t]*)([ \t]+("[^"]*"|\047[^\047]*\047|\([^()]*\)))?[ \t]*$/) { pblank = 2; continue }
    if (hcb || line ~ /^[ \t]*(#|[-*+] |[0-9]+[.)] |\|)/) qopen = 0
    s = prose(line)
    for (i = 1; i <= nc; i++) h[i] += cue_hits(s, C[i])
  }
  for (i = 1; i <= nc; i++) if (h[i]) { O[i] += h[i]; F[i]++; BO[b, i] += h[i]; BF[b, i]++ }
}
END {
  printf "scope_digest=%s\nscope_files=%d\n", ENVIRON["RF_SCOPE"], S
  for (i = 1; i <= nc; i++)
    printf "cue=%s occurrences=%d files=%d saturated=%s\n", C[i], O[i], F[i], (F[i] >= 10 && F[i] * 10 >= S) ? "yes" : "no"
  for (k = 1; k <= nb; k++) for (i = 1; i <= nc; i++) if (BO[order[k], i])
    printf "batch=%s cue=%s occurrences=%d files=%d\n", order[k], C[i], BO[order[k], i], BF[order[k], i]
}
