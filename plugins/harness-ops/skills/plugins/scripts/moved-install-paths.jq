include "fleet-records" {search: "./"};
inputs | . as $r
| [$r.id, $r.scope, (post_record($p[0]; $r.id; $r.scope; null).installPath // "")]
| join("\u001f")
