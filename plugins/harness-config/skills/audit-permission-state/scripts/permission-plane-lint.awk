function finding(sev, check, scope, detail) {
  print "finding " sev " [" check "] " scope " " detail
  n_findings++
}
function prefix_of(b,   c, p) {
  c = index(b, ":")
  if (c < 2) return ""
  p = substr(b, 1, c - 1)
  sub(/[ \t]+$/, "", p)
  return p
}
function value_of(b,   c) {
  c = index(b, ":")
  return c ? substr(b, c + 1) : ""
}
function specifier_body(text,   i, n, depth, ch, start, rest) {
  spec_status = "bare"
  start = index(text, "(")
  if (start == 0) return ""
  depth = 0
  n = length(text)
  for (i = start; i <= n; i++) {
    ch = substr(text, i, 1)
    if (ch == "(") depth++
    else if (ch == ")" && --depth == 0) {
      rest = substr(text, i + 1)
      spec_status = (rest ~ /^[ \t]*$/) ? "ok" : "trailing"
      return substr(text, start + 1, i - start - 1)
    }
  }
  spec_status = "unclosed"
  return substr(text, start + 1)
}

function scope_of(s, surface) { return (s == "project" && surface == "toplevel") ? "project:toplevel" : s }
$1 == "rule" {
  rules[++n_rules] = scope_of($2, $3) SUBSEP $4 SUBSEP text_of(5)
  next
}
$1 == "conf" { conf[scope_of($2, $3) SUBSEP $4] = text_of(5); next }
$1 == "NOTE:" { next }
NF >= 3 {
  n_surfaces++
  if ($3 == "skipped" || $3 == "unreadable" || $3 == "invalid-json") {
    n_unread_surfaces++
    if (!($1 in unread_detail)) unread_order[++n_unread_scopes] = $1
    unread_detail[$1] = unread_detail[$1] (unread_detail[$1] == "" ? "" : "+") $2 ":" $3
  }
  next
}

END {
  if (n_surfaces == 0) exit 2

  split("project project:toplevel local startdir-local", dead_automode, " ")
  for (i in dead_automode) {
    s = dead_automode[i]
    if ((s SUBSEP "autoModePresent") in conf) {
      extra = (s ~ /^project/) ? "" : " (read from local settings before v2.1.207, so this may have been live on an older harness)"
      finding("error", "C2-autoMode", s, "an autoMode section here is never read: the classifier reads autoMode from user settings, managed settings, and inline --settings/SDK JSON only" extra)
    }
  }

  for (i in dead_automode) {
    s = dead_automode[i]
    k = s SUBSEP "defaultMode"
    if (!(k in conf)) continue
    if (conf[k] == "\"auto\"")
      finding("error", "C2-defaultMode", s, "defaultMode:\"auto\" is ignored in project and local settings. Unless a higher-ranked settings file or --permission-mode sets a mode, Claude Code uses the built-in default instead of a defaultMode from ~/.claude/settings.json while this stays — remove it here and set it in user or managed settings, or pass --permission-mode")
    else if (conf[k] == "\"bypassPermissions\"")
      finding("error", "C2-defaultMode", s, "defaultMode:\"bypassPermissions\" is ignored in project and local settings (v2.1.257 and later; before that it took effect from any file). Unless a higher-ranked settings file or --permission-mode sets a mode, the session starts in Manual while this stays — remove it here and set it in user or managed settings, or pass --permission-mode")
  }

  split("project project:toplevel", shared_files, " ")
  for (i in shared_files) {
    if ((shared_files[i] SUBSEP "useAutoModeDuringPlan") in conf)
      finding("error", "C2-planMode", shared_files[i], "useAutoModeDuringPlan is not read from shared project settings — move it to user settings, where it takes effect")
  }

  split("managed user project project:toplevel local startdir-local", all_scopes, " ")
  split("disableAutoMode permissions.disableAutoMode", disable_keys, " ")
  for (i in all_scopes) {
    for (j in disable_keys) {
      k = all_scopes[i] SUBSEP disable_keys[j]
      if (!(k in conf)) continue
      if (conf[k] != "\"disable\"")
        finding("error", "C5-disableType", all_scopes[i], disable_keys[j] " is " conf[k] ", but the documented value is the STRING \"disable\" — any other value is accepted and silently does nothing, so auto mode is NOT disabled here")
    }
  }

  content_field["Bash"] = "command";        content_field["PowerShell"] = "command"
  content_field["Read"] = "file_path";      content_field["Edit"] = "file_path"
  content_field["Write"] = "file_path";     content_field["Grep"] = "path"
  content_field["Glob"] = "path";           content_field["NotebookEdit"] = "notebook_path"
  content_field["WebFetch"] = "url"

  documented_param["WebFetch" SUBSEP "domain"] = 1

  param_only["Agent" SUBSEP "model"] = 1
  param_only["Agent" SUBSEP "isolation"] = 1
  param_only["Bash" SUBSEP "run_in_background"] = 1
  param_only["PowerShell" SUBSEP "run_in_background"] = 1

  # MultiEdit stays listed: a settings file can still carry a rule for the removed tool.
  # https://code.claude.com/docs/en/permissions#read-and-edit
  split("Write NotebookEdit Glob Grep MultiEdit", uncovered_list, " ")
  for (i in uncovered_list) uncovered[uncovered_list[i]] = 1

  for (r = 1; r <= n_rules; r++) {
    split(rules[r], f, SUBSEP)
    scope = f[1]; kind = f[2]; text = f[3]
    tool = tool_of(text)
    body = specifier_body(text)

    if (spec_status == "trailing" || spec_status == "unclosed") {
      finding("error", "C6-malformed", scope, text " — malformed Tool(content) rule: " (spec_status == "trailing" ? "text after the closing parenthesis is not part of the rule" : "the specifier is missing its closing parenthesis") ". Claude Code reports this as invalid settings instead of matching it")
      continue
    }

    is_mcp = (tool ~ /^mcp__/)
    if (is_mcp && spec_status == "ok") {
      mcp_rest = substr(tool, 6)
      mcp_sep = index(mcp_rest, "__")
      mcp_tool = (mcp_sep > 1) ? substr(mcp_rest, mcp_sep + 2) : ""
      if (kind == "allow") {
        finding("error", "C6-mcpParam", scope, text " — Claude Code skips an MCP allow rule with parentheses when loading settings (v2.1.352+); MCP parameter rules apply to deny and ask rules only")
        continue
      }
      if (mcp_sep <= 1) {
        finding("error", "C6-mcpParam", scope, text " — Claude Code skips an MCP parameter rule for a whole server or missing server name (v2.1.352+); name one tool in mcp__<server>__<tool>(param:value) form")
        continue
      }
      if (mcp_tool == "" || index(mcp_rest, "*") > 0) {
        finding("error", "C6-mcpParam", scope, text " — Claude Code skips an MCP parameter rule for a tool or server wildcard pattern (v2.1.352+); name one exact tool in mcp__<server>__<tool>(param:value) form")
        continue
      }
    }

    if (body == "") continue

    pfx = prefix_of(body)

    drive = match(body, /(^|[^A-Za-z0-9])[A-Za-z]:\\/)
    unc = (index(body, "\\\\") == 1) || (index(body, "(\\\\") > 0)
    if (drive > 0)
      finding("error", "C6-winPath", scope, text " — a Windows-style path in a rule cannot match: rule paths are normalized to POSIX form (C:\\dir\\file becomes /c/dir/file), so use the //c/** form instead")
    else if (unc)
      finding("error", "C6-winPath", scope, text " — a UNC path in a rule cannot match: rule paths are normalized to POSIX form before matching, so a UNC host/share prefix never matches. Express the target as a POSIX-form path")

    # A mid-pattern `:*` is a literal colon and a wildcard, and Claude Code 2.1.296 starts without a warning for it.
    # https://code.claude.com/docs/en/permissions#wildcard-patterns
    cs = index(body, ":*")
    before = (cs > 1) ? substr(body, cs - 1, 1) : ""
    refspec_colon = (before ~ /[ \t]/ || (before == "*" && substr(body, cs + 2, 1) == "*"))
    mid_colon_star = (cs > 0 && cs + 1 < length(body) && !refspec_colon && !(substr(body, 1, 1) == "*" && body !~ /[ \t]/))
    is_param_shape = (pfx ~ /^[A-Za-z_][A-Za-z0-9_]*$/) && (value_of(body) !~ /[ \t]/)
    is_param_only = (tool SUBSEP pfx) in param_only
    is_documented = (tool SUBSEP pfx) in documented_param
    param_form = is_param_shape && (kind != "allow" || is_param_only)
    if (!is_mcp && mid_colon_star && !param_form && !is_documented)
      finding("error", "C6-colonStar", scope, text " — the :* prefix form is only recognized at the END of a pattern; here the colon is a literal character and the * a wildcard, so the rule matches only commands containing that literal colon (Bash(git:* push) matches git:<anything> push), not what it looks like it matches")
    if (!is_mcp && mid_colon_star && kind != "allow" && is_param_shape && !is_documented && !is_param_only)
      finding("warning", "C6-colonStarAmbiguous", scope, text " — mid-pattern :* with no trailing space is indistinguishable from a documented parameter form; this rule may be a literal-colon command wildcard or a parameter wildcard — verify which you intended")

    if (kind == "allow" && tool == "Bash") {
      n_words = split(body, words, " ")
      if (n_words > 0) sub(/:\*$/, "", words[n_words])
      for (w = 1; w <= n_words; w++) {
        if (words[w] !~ /^[A-Za-z_][A-Za-z0-9_]*=/) break
        if (index(words[w], "*")) {
          finding("warning", "C6-assignStar", scope, text " — a * in a leading variable assignment of a Bash allow rule draws a startup warning (v2.1.323+); spell the value out, one rule per value")
          break
        }
      }
    }

    colon = index(body, ":")
    if (colon > 1) {
      if (tool in content_field && pfx == content_field[tool])
        finding("error", "C6-contentField", scope, text " — a rule cannot match a tool primary content field by parameter (" tool " uses " content_field[tool] "); Claude Code ignores this rule and warns at startup")
      else if (kind == "allow" && is_param_only)
        finding("warning", "C6-allowParam", scope, text " — parameter matching is documented for deny and ask rules only; an allow rule uses the specifier syntax its own tool defines, so this grant may not take effect as written")
    }

    if (tool in uncovered && colon == 0 && body != "*")
      finding("warning", "C6-uncoveredPath", scope, text " — file permissions are checked against Edit(path) and Read(path) rules only, so a path rule for " tool " is accepted but never consulted (warns at startup, v2.1.210+; a Glob rule passed in --allowedTools is the documented exception)")

    if ((tool == "Read" || tool == "Edit") && colon == 0 && body ~ /\[[^]]*$/) {
      if (kind == "allow")
        finding("warning", "C6-literalPath", scope, text " — an allow rule whose path is not a usable gitignore pattern approves nothing")
      else
        finding("warning", "C6-literalPath", scope, text " — a deny or ask rule whose path is not a usable gitignore pattern guards that exact literal path. It does not fail every other file edit")
    }
  }

  unread_list = ""
  for (i = 1; i <= n_unread_scopes; i++) {
    s = unread_order[i]
    unread_list = unread_list (unread_list == "" ? "" : ", ") s " (" unread_detail[s] ")"
  }
  if (n_unread_surfaces > 0)
    print "LINT-NOTE: " n_unread_surfaces + 0 " surface(s) across " n_unread_scopes + 0 " scope(s) could not be read: " unread_list ". Their configuration was never linted, so a finding count of " n_findings + 0 " covers the surfaces that WERE read and is not a clean bill for the plane."
  print "lint summary findings=" n_findings + 0 " checks_run=13 status=" (n_unread_surfaces > 0 ? "incomplete" : "read")
}
