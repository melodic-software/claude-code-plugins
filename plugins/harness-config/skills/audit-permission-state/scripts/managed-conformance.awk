$1 == "rule" {
  key = $4 SUBSEP text_of(5)
  if ($2 == "managed") {
    if (!(key in managed_seen)) {
      managed_seen[key] = 1
      managed_order[++n_managed] = key
    }
  } else {
    lower[key] = (n_lower[key] > 0) ? lower[key] "," $2 : $2
    n_lower[key]++
  }
  next
}
$1 == "conf" {
  conf[$2 SUBSEP $4] = text_of(5)
  next
}
$1 == "NOTE:" { next }
NF >= 3 {
  n_surfaces++
  if ($1 == "managed" && $2 != "remote-cache") {
    status = $3
    if (status == "present" && $2 != "dropin-dir") n_managed_present++
    else if (status == "skipped" || status == "unreadable" || status == "invalid-json") unread[++n_unread] = $2 " (" status ")"
  }
  next
}

END {
  if (n_surfaces == 0) exit 2

  for (i = 1; i <= n_unread; i++)
    print "MANAGED-NOTE: the managed surface " unread[i] " was NOT read, so this report is incomplete by that surface — it is not evidence that no policy is deployed there."

  print "MANAGED-NOTE: server-managed settings are fetched at sign-in and cached at ~/.claude/remote-settings.json. The cache is not the live policy and has no local path that this report treats as policy; it is not folded into this report. The failure read is the Organization policy line in /status. Run /status and read Setting sources plus the Organization policy line (policy-helper failures and a credential that is signed in but not in use show there); claude doctor shows the same Organization policy line. \"Managed\" here means the LOCAL managed surfaces only; an intent enforced only from the server will not appear below."

  if (n_managed_present == 0) {
    if (n_unread > 0) {
      print "MANAGED-NOTE: no managed surface could be read with content, and " n_unread " surface(s) above could not be read at all — this is NOT evidence that no policy is deployed, only that none could be read here."
      print "managed conformance summary enforced=0 loosenable=0 status=incomplete"
    } else {
      print "MANAGED-NOTE: no local managed policy surface was readable with content, so there is nothing to report conformance against."
      print "managed conformance summary enforced=0 loosenable=0 status=no-local-policy"
    }
    exit 0
  }

  for (i = 1; i <= n_managed; i++) {
    split(managed_order[i], f, SUBSEP)
    kind = f[1]; text = f[2]
    if (kind == "deny") {
      print "managed enforced deny " text
      n_enforced++
    } else {
      tk = tool_of(text)
      earlier_kinds = (kind == "allow") ? "deny ask" : "deny"
      n_earlier = managed_rules_only ? 0 : split(earlier_kinds, earlier, " ")
      beaten = ""; beaten_text = ""
      for (e = 1; e <= n_earlier && beaten == ""; e++) {
        if ((earlier[e] SUBSEP text) in lower) { beaten = earlier[e]; beaten_text = text }
        else if (tk != text && (earlier[e] SUBSEP tk) in lower) { beaten = earlier[e]; beaten_text = tk }
      }
      if (beaten != "") {
        whole = (beaten_text != text) ? " whole-tool" : ""
        print "managed loosenable rule the managed " kind " rule " text " is outranked by a" whole " " beaten " rule (" beaten_text ") in scope(s) " lower[beaten SUBSEP beaten_text] " — evaluation order (deny, then ask, then allow) applies from any scope, so a lower scope changes the outcome without overriding the managed rule"
        n_loosenable++
      } else {
        print "managed enforced " kind " " text
        n_enforced++
      }
    }
  }

  if (("managed" SUBSEP "autoModePresent") in conf) {
    print "managed loosenable autoMode a managed autoMode section is ADDITIVE, not a policy boundary: a developer cannot remove entries it provides, but a developer-added allow entry can override an organization soft_deny entry. For an action that must never run regardless of classifier configuration, use permissions.deny in managed settings, which cannot be overridden"
    n_loosenable++
  }

  for (kk in conf) {
    split(kk, kf, SUBSEP)
    if (kf[1] != "managed") continue
    if (kf[2] != "disableAutoMode" && kf[2] != "permissions.disableAutoMode") continue
    if (conf[kk] == "\"disable\"") {
      print "managed enforced lockout " kf[2] " is set to \"disable\" in managed settings, which prevents auto mode from being used at all"
      n_enforced++
    } else {
      print "managed loosenable lockout " kf[2] " is " conf[kk] " in managed settings, but the documented value is the STRING \"disable\" — any other value is accepted and silently does nothing, so auto mode is NOT disabled"
      n_loosenable++
    }
  }

  print "managed conformance summary enforced=" n_enforced + 0 " loosenable=" n_loosenable + 0 " status=read"
}
