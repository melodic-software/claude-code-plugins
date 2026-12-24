include "version" {search: "./"};
def parent: capture("^(?<p>.*[/\\\\])[^/\\\\]+[/\\\\]*$").p // .;
def fold_siblings:
  if length <= $cap then .
  else group_by(.parent | parent)
    | map(if length > $cap and (.[0].parent | parent) != .[0].parent
          then [{parent: (.[0].parent | parent), count: (map(.count) | add), paths: (map(.paths) | add)}]
          else . end)
    | add
    | group_by(.parent)
    | map({parent: .[0].parent, count: (map(.count) | add), paths: (map(.paths) | add)})
  end;
.catalog_versions as $cv
| ([.installed[]? | select(.currentProject == true) | .id]) as $here
| ([.installed[]? | select(.projectPathPresent == false)]) as $absent
| ([.installed[]? | select(.projectPathIsHome == true)
    | select(($cv[.id] | version_triple) as $c | (.version | version_triple) as $v
             | ($c == null or $v == null or $v < $c)
               and (($left_to_step3a and .projectPathPresent == true and $c != null and $v != null) | not))]) as $homes
| {auto_update: .marketplace.autoUpdate,
   user_home_records: {total: ($homes | length),
                       paths: ($homes | map(.projectPath) | unique)},
   catalog_source: (.marketplace.source // null),
   user_scope_orphans: (.user_scope_orphans // []),
   delisted: (.delisted // []),
   delisted_project: (.delisted_project // []),
   delisted_settings_only: (.delisted_settings_only // []),
   stale_project_records: (($absent | group_by(.projectPath | parent)
                            | map({parent: (.[0].projectPath | parent), count: length,
                                   paths: (map(.projectPath) | unique | length)})
                            | fold_siblings
                            | sort_by(-.count, .parent)) as $groups
                           | {total: ($absent | length),
                              paths: ($absent | map(.projectPath) | unique | length),
                              project: ($absent | map(select(.scope == "project")) | length),
                              "local": ($absent | map(select(.scope == "local")) | length),
                              by_parent: $groups[:$cap],
                              more_parents: ([0, ($groups | length) - $cap] | max),
                              list_file: (if $list_file == "" then null else $list_file end)}),
   in_repo_records: ($here | length),
   in_repo_ids: $here}
