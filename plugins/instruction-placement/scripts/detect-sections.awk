function flush_section(endline,   markerlist) {
  if (sec_start == 0) return
  printf "SECTION\t%s\t%d\t%d\t%d\t%s\n", path, sec_start, endline, sec_level, sec_head
  if (norm_hits > 0) {
    delete arr
    n = 0
    for (m in seen_marker) { n++; arr[n] = m }
    for (i = 1; i <= n; i++)
      for (j = i + 1; j <= n; j++)
        if (arr[j] < arr[i]) { t = arr[i]; arr[i] = arr[j]; arr[j] = t }
    markerlist = ""
    for (i = 1; i <= n; i++) markerlist = markerlist (i == 1 ? "" : ",") arr[i]
    printf "SIGNAL\t%s\t%d\t%d\t%s\n", path, sec_start, norm_hits, markerlist
  }
  for (h in hints) printf "HINT\t%s\t%d\t%s\n", path, sec_start, h
  delete seen_marker
  delete hints
  norm_hits = 0
}
function scan(table,   k) {
  for (k in table)
    if (index($0, k) && $0 ~ ("(^|[^A-Za-z#+])" k "([^A-Za-z#+]|$)")) seen[lsec "\t" table[k]] = 1
}
function finish_file(nlines,   s, p) {
  flush_section(nlines)
  for (s in seen) { split(s, p, "\t"); printf "HINT\t%s\t%s\tlang\t%s\n", path, p[1], p[2] }
  delete seen
}
function display(name) {
  if (substr(name, 1, 1) != "/") sub(/^\.\//, "", name)
  return name
}
function start_file() {
  file = FILENAME
  path = display(file)
  base = NR - 1
  sec_start = 0; sec_level = 0; sec_head = ""; norm_hits = 0; fm = 0; fence = 0; lsec = 0
  delete seen_marker
  delete hints
}
BEGIN {
  split(ENVIRON["IP_TIERS"], tiers, "\n")
  for (i = 1; i < ARGC; i++) {
    names[i] = ARGV[i]
    if ((getline probe < ARGV[i]) < 0) ARGV[i] = ""
    close(names[i])
  }
  wcfile = ENVIRON["IP_WC_FILE"]
  while ((getline wl < wcfile) > 0)
    if (match(wl, /^ *[0-9]+ /)) {
      wname = substr(wl, RLENGTH + 1)
      if (wname != "total") wc[wname] = substr(wl, 1, RLENGTH - 1) + 0
    }
  close(wcfile)
  split(".claude .github .git .work .vscode .idea .venv .cursor .devin " \
        ".windsurf .local .env .gitignore .gitattributes .editorconfig " \
        ".npmrc .nvmrc .dockerignore .clinerules .cursorrules", dd, " ")
  for (i in dd) dotdirs[dd[i]] = 1
  split("must never always required prohibited forbidden", pos, " ")
  unambiguous["TypeScript"]=".ts"; unambiguous["typescript"]=".ts"
  unambiguous["JavaScript"]=".js"; unambiguous["javascript"]=".js"
  unambiguous["PowerShell"]=".ps1"; unambiguous["powershell"]=".ps1"
  unambiguous["Terraform"]=".tf"; unambiguous["terraform"]=".tf"
  unambiguous["Kotlin"]=".kt"; unambiguous["kotlin"]=".kt"
  unambiguous["Python"]=".py"; unambiguous["python"]=".py"
  unambiguous["csharp"]=".cs"; unambiguous["C#"]=".cs"
  unambiguous["YAML"]=".yml"; unambiguous["yaml"]=".yml"

  ambiguous["Go"]=".go"; ambiguous["Rust"]=".rs"; ambiguous["Swift"]=".swift"
  ambiguous["Java"]=".java"; ambiguous["Ruby"]=".rb"; ambiguous["PHP"]=".php"
  ambiguous["SQL"]=".sql"; ambiguous["Bash"]=".sh"; ambiguous["Shell"]=".sh"

  anypos = ""
  for (i in pos) anypos = anypos (anypos == "" ? "" : "|") pos[i]
  anylang = ""
  for (k in unambiguous) anylang = anylang (anylang == "" ? "" : "|") k
  for (k in ambiguous) anylang = anylang "|" k
}

FNR == 1 {
  if (file != "") finish_file(NR - 1 - base)
  start_file()
}

FNR == 1 && $0 == "---" { fm = 1; next }
fm && $0 == "---" { fm = 0; next }
fm { next }

/^[[:space:]]*(```|~~~)/ { fence = !fence; next }
fence { next }

/^#+[[:space:]]/ { lsec = FNR }

/^#{1,6}[[:space:]]/ {
  flush_section(FNR - 1)
  lvl = 0
  while (substr($0, lvl + 1, 1) == "#") lvl++
  sec_start = FNR
  sec_level = lvl
  sec_head = $0
  sub(/^#+[[:space:]]*/, "", sec_head)
  gsub(/\t/, " ", sec_head)
  next
}

{
  line = tolower($0)
  if (line ~ anypos)
    for (i in pos)
      if (index(line, pos[i]) && line ~ ("(^|[^a-z])" pos[i] "([^a-z]|$)")) { norm_hits++; seen_marker[pos[i]] = 1 }
  if (line ~ /(^|[^a-z])do not([^a-z]|$)/)   { norm_hits++; seen_marker["do-not"] = 1 }
  if (line ~ /(^|[^a-z])don't([^a-z]|$)/) { norm_hits++; seen_marker["do-not"] = 1 }
  if (line ~ /(^|[^a-z])prefer([^a-z]|$)/)   { norm_hits++; seen_marker["prefer"] = 1 }

  src = " " $0
  while (match(src, /[^A-Za-z0-9]\.[A-Za-z][A-Za-z0-9.]*/)) {
    tok = substr(src, RSTART + 1, RLENGTH - 1)
    after = substr(src, RSTART + RLENGTH, 1)
    sub(/\.+$/, "", tok)
    if (after != "/" && tok ~ /^\.[a-z][a-z0-9.]*$/ && length(tok) < 24 &&
        !(tok in dotdirs)) {
      hints["ext\t" tok] = 1
      if (index(substr(tok, 2), ".") > 0) {
        n = split(tok, segs, ".")
        if (segs[n] != "") hints["ext\t." segs[n]] = 1
      }
    }
    src = substr(src, RSTART + RLENGTH)
  }
  src = $0
  while (match(src, /`[A-Za-z0-9_.\/-]+\/`?/)) {
    tok = substr(src, RSTART + 1, RLENGTH - 1)
    sub(/`$/, "", tok)
    if (tok ~ /\/$/) hints["dir\t" tok] = 1
    src = substr(src, RSTART + RLENGTH)
  }
  if ($0 !~ /^#+[[:space:]]/ && $0 ~ anylang) {
    scan(unambiguous)
    scan(ambiguous)
  }
}
END {
  if (file != "") finish_file(NR - base)
  for (i = 1; i < ARGC; i++)
    printf "FILE\t%s\t%s\t%d\n", display(names[i]), tiers[i], (names[i] in wc ? wc[names[i]] : 0)
}
