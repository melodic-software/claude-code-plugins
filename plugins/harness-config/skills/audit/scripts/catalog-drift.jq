include "plugin-catalog" {search: "./"};

def similar($a; $b):
  (($a | length) >= 4 and ($b | length) >= 4 and ($a[0:4] == $b[0:4] or $a[-4:] == $b[-4:]))
  or (($a | length) >= 5 and ($b | contains($a)))
  or (($b | length) >= 5 and ($a | contains($b)));

def follow($map; $start):
  (($map | keys) | length) as $limit
  | reduce range(0; $limit + 1) as $step (
      {cur: $start, seen: [], kind: "walk"};
      . as $state
      | if $state.kind != "walk" then $state
        elif ($state.seen | index($state.cur)) != null then $state | .kind = "cycle"
        elif ($map | has($state.cur) | not) then
          if ($state.seen | length) == 0 then $state | .kind = "absent"
          else $state | .kind = "rename" | .to = $state.cur
          end
        else
          ($map[$state.cur]) as $v
          | $state
          | .seen += [$state.cur]
          | if $v == null then .kind = "removed"
            elif ($v | type) == "string" then .cur = $v
            else .kind = "bad"
            end
        end)
  | if .kind == "walk" then .kind = "cycle" else . end;

($s[0] | mk($i).key) as $k
| ("@" + $k) as $suf
| ([.plugins[]? | objects | .name | strings] | unique) as $up
| [$s[0] | ep | to_entries[] | select(.key | endswith($suf))
    | {name: (.key | .[0:(length - ($suf | length))]), value}] as $pairs
| ($pairs | map(.name) | unique) as $local
| ($local - $up) as $orphans
| ($up - $local) as $new
| (.renames | if type == "object" then . else {} end) as $map
| [$orphans[] as $o | follow($map; $o) as $f
    | {name: $o, follow: $f,
       enabled: ([$pairs[] | select(.name == $o)] | first | .value)}] as $class
| {key: $k, status: "ok", source: $src, skip_reason: "",
   orphans: [$class[] | select(.follow.kind != "removed" and .follow.kind != "rename")
     | {name, marketplace: $k, enabled}
       + (if .follow.kind == "cycle" then {reason: "renames chain cycles"}
          elif .follow.kind == "bad" then {reason: "renames map value is not a name or null"}
          else {} end)],
   new_upstream: [$new[] | {name: ., marketplace: $k}],
   renames: (
     [$class[] | select(.follow.kind == "rename" and (.follow.to | type) == "string")
       | {from: .name, to: .follow.to, marketplace: $k, source: "renames"}]
     + [$class[] | select(.follow.kind == "absent") | .name as $o
       | $new[] as $n | select(similar($o; $n))
       | {from: $o, to: $n, marketplace: $k, source: "heuristic"}]),
   removed: [$class[] | select(.follow.kind == "removed")
     | {name, marketplace: $k, enabled, reason: "removed per catalog renames map"}]}
