def actionable: select(.versionsMatch == false)
  | select(([.scopes[]? | select(.projectPathIsHome != true) | .version] | unique | length) > 1);

def post_record($p; $id; $sc; $path):
  first($p.installed[]? | select(.id == $id and .scope == $sc
    and (if $path == null then ($sc == "user" or .currentProject == true) else .projectPath == $path end)));
