include "converge-rows" {search: "./"};
include "question-groups" {search: "./"};
def classify:
  . as $r
  | (if $r.needsCheck then $committed[$r.projectPath] // "unknown" else null end) as $tracking
  | ($tracking == "unknown" or ($tracking == "tracked" and $r.entry != "absent")) as $committed_enable
  | ($committed_enable and $tracking == "tracked") as $restorable
  | (if $r.worktree then (if $r.userHolds then "uninstall" else "none" end)
     elif $r.scope == "user" then "update"
     elif $r.userHolds and ($r.scope == "local" or ($committed_enable | not)) then "uninstall"
     elif $restorable and $r.siblingWorktree then "uninstall"
     else "update" end) as $strategy
  | (if $r.class == "blocked-catalog" and $strategy != "update" then "actionable" else $r.class end) as $class
  | ($r.scope == "user" or ($r.projectPath | type) != "string") as $bare
  | (if $bare then "" else "(cd " + ($r.projectPath | shq) + " && " end) as $pre
  | (if $bare then "" else ")" end) as $post
  | (($r.worktree and $r.scope == "project") or $restorable) as $restore
  | ($restorable and ($r.worktree | not)) as $restored_main
  | (if $restored_main then "removes a committed enabledPlugins entry only when .claude/settings.json has uncommitted edits"
     else "removes a committed enabledPlugins entry" end) as $entry_warning
  | def cmd($s):
      if $s == "uninstall" then $pre + (if $restore then "dirty=$(git status --porcelain -- .claude/settings.json) && " else "" end)
        + "claude plugin uninstall " + $r.id + " -s " + $r.scope + " --keep-data"
        + (if $restore then " && { [ -n \"$dirty\" ] || git restore --source=HEAD -- .claude/settings.json 2>/dev/null || true; }" else "" end) + $post
      elif $s == "update" then $pre + "claude plugin update " + $r.id + " -s " + $r.scope + $post
      else null end;
    cmd($strategy) as $cmd
  | (if $class != "actionable" then null
     elif $strategy == "update" and $committed_enable
     then {strategy: "uninstall", command: cmd("uninstall"), warning: $entry_warning}
     elif $strategy == "uninstall" and $r.class != "blocked-catalog"
     then {strategy: "update", command: cmd("update"),
           warning: (if $r.siblingWorktree then "a linked worktree holds a record of this id, and update can land on it instead" else null end)}
     else null end) as $alt
  | {id: $r.id, scope: $r.scope, version: $r.version, highest: $r.highest,
     class: $class, strategy: $strategy,
     command: (if $class == "actionable" or ($class == "worktree" and $strategy == "uninstall") then $cmd else null end),
     default: ($class == "actionable" or ($class == "worktree" and ($committed_enable | not) and $strategy == "uninstall")),
     warning: (if $strategy == "uninstall" and $committed_enable
               then $entry_warning else null end),
     alternative: $alt,
     why: (if $class == "blocked-home" then "projectPath is a user home directory; its .claude/settings.json is user settings"
           elif $class == "blocked-absent" then "projectPath is not present on this machine; the cd cannot run"
           elif $class == "worktree" and $strategy == "none" then "linked worktree: update is not offered, and no uninstall would bring it current"
           elif $class == "worktree" then "linked worktree: update is not offered; uninstall clears the record"
           elif $class == "blocked-catalog" then "the catalog reads below the highest installed version; update would roll back"
           elif $restored_main and $strategy == "uninstall" then "a linked worktree holds a record of this id, so update can land on it; user scope holds the highest version, and a clean tracked .claude/settings.json is restored after the uninstall"
           elif $strategy == "uninstall" then "user scope holds the highest version and the id is not enabled in tracked project settings"
           elif $r.scope == "user" or ($r.userHolds | not) then "a project or local scope holds the highest version"
           else "the tracked project settings enable the id, and uninstall would remove it" end),
     projectPath: $r.projectPath};
[lagging | classify] as $rows
| {marketplace: .marketplace.name,
   counts: ({rows: ($rows | length),
             paths: ([$rows[] | select(.projectPath != null) | .projectPath] | unique | length)}
            + ([$rows[] | .class] | group_by(.) | map({key: .[0], value: length}) | from_entries
               | {actionable: (.actionable // 0), worktree: (.worktree // 0),
                  "blocked-absent": (.["blocked-absent"] // 0),
                  "blocked-home": (.["blocked-home"] // 0),
                  "blocked-catalog": (.["blocked-catalog"] // 0)})),
   groups: ($rows | sort_by([.projectPath // "", .id, .scope]) | group_by(.projectPath)
            | map({projectPath: .[0].projectPath, rows: map(del(.projectPath))}
                  | . + {question_calls: ([.rows | to_entries[] | select(.value.command != null) | .key]
                                          | question_calls)}))}
