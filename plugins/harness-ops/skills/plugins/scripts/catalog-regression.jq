include "version" {search: "./"};
($a[0].catalog_versions // {}) as $before | ($b[0].catalog_versions // {}) as $after
| [$before | to_entries[]
   | select(version_direction(.value; $after[.key]) == "backward")
   | "\(.key) \(.value) \($after[.key])"]
