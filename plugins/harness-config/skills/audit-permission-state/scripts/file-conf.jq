def emit($k; $v): "\($k) \($v)";
def raw($k): if has($k) then emit($k; .[$k] | tojson) else empty end;
def field(o; $f; $k): o | if type == "object" and has($f) then emit($k; .[$f] | tojson) else empty end;
[
  field(.autoMode; "classifyAllShell"; "classifyAllShell"),
  (if has("autoMode") then emit("autoModePresent"; "true") else empty end),
  first(field(.permissions; "defaultMode"; "defaultMode"), raw("defaultMode")),
  raw("useAutoModeDuringPlan"),
  raw("disableAutoMode"),
  field(.permissions; "disableAutoMode"; "permissions.disableAutoMode"),
  raw("allowManagedPermissionRulesOnly"),
  (if has("prependPlugins")
     then emit("prependPluginsNamesGuard"; (.prependPlugins | type == "array"
       and any(.[]; . == "sec-default@builtin" or . == "cc-plugin-sec-default@builtin")) | tojson)
   else empty end),
  field(.pluginConfigs | objects | .["cc-plugin-sec-default@builtin"] | objects | .options;
    "allowModsToOverrideDenyRules"; "modsOverrideDenyRules")
] | .[]
