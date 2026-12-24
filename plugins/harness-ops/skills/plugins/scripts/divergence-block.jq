include "version" {search: "./"};
include "fleet-records" {search: "./"};
. as {$moved, $would}
| ($q[0] | if ($would | length) == 0 then . else
    .catalog_versions as $cv
    | ([.installed[]? | select(.currentProject == true) | {id, scope, path: .projectPath}]) as $cur
    | ([$would[] | . as $w
        | if .current == true then ($cur[] | select(.id == $w.id and .scope == $w.scope))
          else {id, scope, path} end]) as $wp
    | .divergences |= map(.id as $id | (.scopes |= map(
        . as $s
        | if $s.linkedWorktree != true and $s.projectPathIsHome != true
             and any($wp[]; .id == $id and .scope == $s.scope and .path == $s.projectPath)
             and version_direction($s.version; $cv[$id]) == "forward"
          then .version = $cv[$id] else . end))
      | ($cv[$id] | version_triple) as $c
      | if $c != null and $c > (.highest | version_triple)
           and any(.scopes[]; .projectPathIsHome != true and .version == $cv[$id])
        then .highest = $cv[$id] else . end)
  end) as $qq
| ([$qq.installed[]? | select(.currentProject == true) | .projectPath]) as $curp
| def act: [.divergences[]? | actionable | .id];
def pin_class:
  if .class == "blocked-absent" then "blocked"
  elif .class == "worktree" and (.projectPath as $pp | $curp | index($pp)) == null then "worktree"
  else "actionable" end;
def row_class:
  [.scopes[]? | select(.projectPathIsHome != true)] as $s
  | (.highest | version_triple) as $top
  | [$s[] | select((.projectPath // "") != "")
     | select($top == null or (.version | version_triple) != $top)
     | pin_class] as $c
  | if ($c | length) == 0 or ($c | index("actionable")) != null then "actionable"
    elif ($c | index("worktree")) != null then "worktree"
    else "blocked" end;
def diverging_records:
  .id as $id
  | [.scopes[]? | select(.projectPathIsHome != true)] as $s
  | (.highest | version_triple) as $top
  | [$s[] | select($top == null or (.version | version_triple) != $top)] as $d
  | (if ($d | length) > 0 then $d else $s end)
  | map({id: $id, scope, version, projectPath: (.projectPath // null),
         class: (if (.projectPath // "") != "" then pin_class else null end)});
($moved | map(.id)) as $conc
| ($p[0] | act) as $pre | ($m[0] | act) as $mid | ($qq | act) as $post
| ($post - $pre) as $new
| [$new[] | select(. as $i | $conc | index($i))] as $by_conc
| ($new - $by_conc) as $by_step
| ([$qq.installed[]? | select(.currentProject == true) | .id]) as $here
| ([$qq.divergences[]? | actionable | {id, c: row_class}]) as $rows
| ([$rows[] | select(.c == "actionable")]) as $act_rows
| ([$qq.divergences[]? | actionable | diverging_records[]]) as $records
| ([$records[] | select((.projectPath // "") != "")]
   | group_by(.projectPath)
   | map((map(.id) | unique) as $ids
         | {path: .[0].projectPath, class: .[0].class, count: length, ids: $ids[:$cap],
            more: ([($ids | length) - $cap, 0] | max)})
   | sort_by(({actionable: 0, worktree: 1, blocked: 2}[.class // ""] // 0), -.count, .path)) as $paths
| {pre: ($pre | length), mid: ($mid | length), post: ($post | length),
   new_total: ($new | length),
   new_by_interval: {in_repo: ([$by_step[] | select(. as $i | $mid | index($i))] | length),
                     user_sweep: ([$by_step[] | select(. as $i | $mid | index($i) | not)] | length),
                     concurrent: ($by_conc | length)},
   pre_existing: (($post | length) - ($new | length)),
   actionable_here: ([$act_rows[] | select(.id as $i | $here | index($i))] | length),
   actionable_elsewhere: ([$act_rows[] | select(.id as $i | $here | index($i) | not)] | length),
   in_worktrees: ([$rows[] | select(.c == "worktree")] | length),
   blocked: ([$rows[] | select(.c == "blocked")] | length),
   records: [$records[] | del(.class)],
   by_path: [$paths[] | select(.class != "blocked")],
   blocked_paths: ([$paths[] | select(.class == "blocked")]
                   | {paths: length, records: (map(.count) | add // 0)}),
   by_path_all: $paths}
