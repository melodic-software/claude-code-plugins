def f(g): first((try g catch empty), "") | tostring;
def fields: map(. + "\u0000") | add;
def lever_value($k): [.levers[]? | select(.key == $k)] | map("\(.scope)=\(.value | tostring)") | join(", ");
def disable_all_rank($on):
  if . == "managed" then 4
  elif . == "local" then 3
  elif . == "user" then 2
  elif . == "project" then (if $user_outranks_project then 1 else 2 end)
  elif $on then 5
  else 0
  end;
def disable_all_active:
  ([.levers[]?
    | select(.key == "disableAllHooks" and (.value == true or .value == "true" or .value == false or .value == "false"))
    | (.value == true or .value == "true") as $on
    | {rank: (.scope | disable_all_rank($on)), on: (if $on then 1 else 0 end)}]
   | sort_by([.rank, .on])
   | last
   | .on // 0);
def mod_rows($k): [.mod_plane[]? | select(.key == $k) | [.scope, (.value | tojson)] | @tsv] | join("\n");
[f(.inventory // "none"),
 f(disable_all_active),
 f([.levers[]? | select(
   (.key == "allowManagedHooksOnly" and (.value == true or .value == "true"))
   or (.key == "strictPluginOnlyCustomization" and (
     (.value == true or .value == "true")
     or ((.value | type) == "array" and ((.value | index("hooks")) != null))
   ))
 )] | length),
 f(.lever_state // "complete"),
 f(.managed_scope // false),
 f([.plugins[]? | [.plugin, .status, (.path // "")] | @tsv] | join("\n")),
 f([.hooks[]? | [.source, .event, .matcher, .command, ((.timeout // "-") | tostring), (.type // "command"), ((.if // "-") | if . == "" then "-" else . end), ((.args // []) | tojson)] | @tsv] | join("\n")),
 f([.divergence[]? | . + {mk: (.plugin | split("@") | .[1] // "")}] | group_by(.mk) | map([.[0].mk, (length | tostring), .[0].loaded, .[0].cached] | @tsv) | join("\n")),
 f(lever_value("disableAllHooks")), f(lever_value("allowManagedHooksOnly")), f(lever_value("strictPluginOnlyCustomization")),
 f(mod_rows("prependPlugins")), f(mod_rows("appendPlugins")), f(mod_rows("disableSideloadFlags")),
 f(mod_rows("allowManagedModsOnly")), f(mod_rows("allowModsToOverrideDenyRules"))] | fields
