BEGIN {
  split("REGEX REGEX_SQ RULE RULE_SQ SCOPE_SPECS_ARRAY SCOPE_EXEMPTS_ARRAY ROOTS_HUMAN ROOTS_PLAIN " \
        "EXEMPT_BASENAMES_ARRAY EXEMPT_BASENAMES_HUMAN EXEMPT_PATHS_ARRAY EXEMPT_PATHS_HUMAN " \
        "EXEMPT_EXTENSIONS_ARRAY EXEMPT_EXTENSIONS_HUMAN EXEMPT_PATH_SEEDS_ARRAY EXEMPT_EXT_SEEDS_ARRAY " \
        "RULE_PATHS SCRIPT_NAME TEST_NAME SCRIPT_PATH SCRIPT_STEM ROOT_HOP " \
        "PRIMARY_ROOT PROBE_OK PROBE_BAD_ARRAY SHEBANG", names, " ")
  for (n = 1; n in names; n++) {
    k[n] = "@@" names[n] "@@"
    v[n] = ENVIRON["GFG_" names[n]]
  }
  n--
}
{
  line = $0
  for (i = 1; i <= n; i++) {
    out = ""
    rest = line
    while ((p = index(rest, k[i])) > 0) {
      out = out substr(rest, 1, p - 1) v[i]
      rest = substr(rest, p + length(k[i]))
    }
    line = out rest
  }
  print line
}
