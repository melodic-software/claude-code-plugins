include "version" {search: "./"};
def shq: ([39] | implode) as $q | $q + gsub($q; $q + "\\" + $q + $q) + $q;
def lagging:
  .divergences[]? | select(.versionsMatch == false) | . as $d
  | ($d.highest | version_triple) as $hi
  | select($hi != null)
  | $d.scopes[]
  | select((.version | version_triple) as $t | $t != null and $t < $hi)
  | {id: $d.id, scope, version, highest: $d.highest, class,
     projectPath: (.projectPath // null),
     worktree: (.linkedWorktree == true),
     entry: (.projectEnabledEntry // null),
     userHolds: $d.userHolds,
     siblingWorktree: any($d.scopes[]; .linkedWorktree == true)}
  | . + {needsCheck: (.scope == "project" and .userHolds and .class != "blocked-home" and .class != "blocked-absent")};
