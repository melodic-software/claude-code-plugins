include "version" {search: "./"};
include "fleet-records" {search: "./"};
($post[0] | if type == "object" then . else {} end) as $q
| ($pre[0] | if type == "object" then . else {} end) as $p
| [$rows[0][] | select(.result == "called")
   | . + {new: (post_record($q; .id; .scope; .path).version // null)}
   | . + {moved: ((.new | version_triple) != null and (.old | version_triple) < (.new | version_triple))}] as $called
| {updated: [$called[] | select(.moved) | {id, scope, path, old, new}],
   not_moved: [$called[] | select((.moved | not) and (.record_label != "" or .home))
               | {id, scope, path, version: (.new // .old), catalog,
                  label: (if .record_label != "" then .record_label else "user home" end)}],
   failed: ([$rows[0][] | select(.result == "failed") | {id, scope, path, reason, stopped}]
            + [$called[] | select((.moved | not) and .record_label == "" and (.home | not))
               | {id, scope, path, stopped: false,
                  reason: ("the record did not move: still at \(.new // "an unread version"), the catalog reads \(.catalog)")}]),
   would_update: [$rows[0][] | select(.result == "would") | {id, scope, path, old, catalog, label}],
   skipped: {records: ($skipped | length), paths: ($skipped | map(.path) | unique | length)},
   catalog_moved: (($p.catalog_versions // {}) as $a | ($q.catalog_versions // {}) as $b
                   | [$a | keys[] | select($b[.] != null and $a[.] != null and $a[.] != $b[.])] | length)}
