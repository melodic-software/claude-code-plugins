# GENERATED from plugins/testing/skills/audit/scripts/classify-files.awk by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
function glob_to_ere(g,    i, n, c, out) {
  out = "^"
  n = length(g)
  for (i = 1; i <= n; i++) {
    c = substr(g, i, 1)
    if (c == "*") out = out ".*"
    else if (c == "?") out = out "."
    else if (index(".+^$()|{}\\", c) > 0) out = out "\\" c
    else out = out c
  }
  return out "$"
}

function load_regex_file(path, arr,    line, n) {
  n = 0
  if (path == "") return 0
  while ((getline line < path) > 0) {
    sub(/\r$/, "", line)
    if (line != "") arr[++n] = line
  }
  close(path)
  return n
}

function add_alt(arr, id, re) { arr[id] = (arr[id] != "" ? arr[id] "|" : "") re }

BEGIN {
  N_ADAPT = 0
  while ((getline line < ADAPTER_TABLE) > 0) {
    sub(/\r$/, "", line)
    split(line, f, "\t")
    id = f[1]; key = f[2]; val = f[3]
    if (!(id in SEEN_ID)) {
      SEEN_ID[id] = 1
      ADAPT_ID[++N_ADAPT] = id
    }
    if (key == "files") add_alt(A_GLOB, id, glob_to_ere(val))
    else if (key == "claim_by_content.files") add_alt(A_CGLOB, id, glob_to_ere(val))
    else if (key == "claim_by_content.any_regex") add_alt(A_CRE, id, "(" val ")")
    else if (key == "detect.any_regex") add_alt(A_DRE, id, "(" val ")")
  }
  close(ADAPTER_TABLE)

  N_EXCL = load_regex_file(EXCL_FILE, EXCL_RE)
  N_INCL = load_regex_file(INCL_FILE, INCL_RE)
  ROOT_PFX = ROOT "/"
  ROOT_PFX_LEN = length(ROOT_PFX)
}

function matches_any(rel, res, n,    i) {
  for (i = 1; i <= n; i++) if (rel ~ res[i]) return 1
  return 0
}

function classify_with_content(path, cand_n, cand_id, cand_kind,    i, id, ln, rc, hit_c, hit_d, first, need_more) {
  for (i = 1; i <= cand_n; i++) {
    hit_c[i] = (cand_kind[i] == "g") ? 1 : 0
    hit_d[i] = 0
  }
  while ((rc = (getline ln < path)) > 0) {
    need_more = 0
    for (i = 1; i <= cand_n; i++) {
      id = cand_id[i]
      if (!hit_c[i] && A_CRE[id] != "" && ln ~ A_CRE[id]) hit_c[i] = 1
      if (!hit_d[i] && A_DRE[id] != "" && ln ~ A_DRE[id]) hit_d[i] = 1
      if (hit_c[i] && hit_d[i] && i == 1) {
        close(path)
        return id
      }
      if (!hit_c[i] || (A_DRE[id] != "" && !hit_d[i])) need_more = 1
    }
    if (!need_more) break
  }
  close(path)

  first = ""
  for (i = 1; i <= cand_n; i++) {
    if (!hit_c[i]) continue
    id = cand_id[i]
    if (hit_d[i]) return id
    if (first == "" || (A_DRE[first] != "" && A_DRE[id] == "")) first = id
  }
  return first
}

{
  path = $0
  sub(/\r$/, "", path)
  if (path == "") next
  if (path in SEEN_PATH) next
  SEEN_PATH[path] = 1

  nparts = split(path, parts, "/")
  base = parts[nparts]

  if (substr(path, 1, ROOT_PFX_LEN) == ROOT_PFX) rel = REPO_PREFIX substr(path, ROOT_PFX_LEN + 1)
  else rel = REPO_PREFIX path

  if (base ~ /^playwright\.config\.(ts|js|mts|mjs|cts|cjs)$/) {
    print "CFG\t" path
  }
  if (SCAN_RETRY) {
    if (base ~ /^(\.?pytest\.(toml|ini)|pyproject\.toml|tox\.ini|setup\.cfg)$/) {
      print "RCPY\t" path
    }
    if (base ~ /^vit(e|est)\.config\.(ts|mts|cts|js|mjs|cjs)$/) {
      print "RCVT\t" path
    }
    if (base ~ /\.(js|jsx|mjs|cjs|ts|tsx|mts|cts)$/) {
      if (!matches_any(rel, EXCL_RE, N_EXCL)) print "JSCHECK\t" path
    }
  }

  cand_n = 0
  for (i = 1; i <= N_ADAPT; i++) {
    id = ADAPT_ID[i]
    if (A_GLOB[id] != "" && base ~ A_GLOB[id]) {
      cand_n++; cand_id[cand_n] = id; cand_kind[cand_n] = "g"
    } else if (A_CGLOB[id] != "" && base ~ A_CGLOB[id]) {
      cand_n++; cand_id[cand_n] = id; cand_kind[cand_n] = "c"
    }
  }

  forced = matches_any(rel, INCL_RE, N_INCL)
  if (cand_n == 0 && !forced) next

  if (matches_any(rel, EXCL_RE, N_EXCL)) {
    print "EXCL\t" path
    next
  }

  if (cand_n == 1 && cand_kind[1] == "g") {
    print "TEST\t" cand_id[1] "\t" path
    next
  }

  if (cand_n == 0) {
    print "TEST\t-\t" path
    next
  }

  picked = classify_with_content(path, cand_n, cand_id, cand_kind)
  if (picked != "" || forced) {
    print "TEST\t" (picked != "" ? picked : "-") "\t" path
  }
}
