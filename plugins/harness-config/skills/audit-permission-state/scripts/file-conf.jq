def emit($k; $v): "\($k) \($v)";
def raw($k): if has($k) then emit($k; .[$k] | tojson) else empty end;
[
  (if (.autoMode | type) == "object" and (.autoMode | has("classifyAllShell"))
     then emit("classifyAllShell"; .autoMode.classifyAllShell | tojson) else empty end),
  (if has("autoMode") then emit("autoModePresent"; "true") else empty end),
  (if (.permissions | type) == "object" and (.permissions | has("defaultMode"))
     then emit("defaultMode"; .permissions.defaultMode | tojson)
   elif has("defaultMode") then emit("defaultMode"; .defaultMode | tojson) else empty end),
  raw("useAutoModeDuringPlan"),
  raw("disableAutoMode"),
  (if (.permissions | type) == "object" and (.permissions | has("disableAutoMode"))
     then emit("permissions.disableAutoMode"; .permissions.disableAutoMode | tojson) else empty end),
  raw("allowManagedPermissionRulesOnly"),
  (if has("prependPlugins")
     then emit("prependPluginsNamesGuard"; (.prependPlugins | type == "array"
       and any(.[]; . == "sec-default@builtin" or . == "cc-plugin-sec-default@builtin")) | tojson)
   else empty end),
  (if (.pluginConfigs | type) == "object"
      and (.pluginConfigs["cc-plugin-sec-default@builtin"] | type) == "object"
      and (.pluginConfigs["cc-plugin-sec-default@builtin"].options | type) == "object"
      and (.pluginConfigs["cc-plugin-sec-default@builtin"].options | has("allowModsToOverrideDenyRules"))
     then emit("modsOverrideDenyRules"; .pluginConfigs["cc-plugin-sec-default@builtin"].options.allowModsToOverrideDenyRules | tojson)
   else empty end)
] | .[]
