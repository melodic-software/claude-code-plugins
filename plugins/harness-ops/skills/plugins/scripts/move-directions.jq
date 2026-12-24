include "version" {search: "./"};
include "fleet-records" {search: "./"};
. as $p
| $moves | gsub("\r"; "") | split("\n")[] | select(length > 0)
| . as $line | split("\t") as $f | $f[1] as $id
| (post_record($p; $id; $f[2]; null) // {}) as $r
| ($r.version // "" | tostring) as $post_v
| ($p.catalog_versions[$id]? // "" | tostring) as $ncat
| [$line, $post_v, $ncat,
   (if $r.currentProject == true then $r.label // "" else "" end | tostring),
   version_direction($post_v; $ncat), version_direction($f[3]; $post_v),
   version_direction($f[3]; $f[4])]
| join("\u001f")
