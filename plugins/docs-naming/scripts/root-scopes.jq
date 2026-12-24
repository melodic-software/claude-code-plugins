def any_case:
  ascii_downcase | split("")
  | map(if test("^[a-z]$") then "[" + . + ascii_upcase + "]" else . end)
  | join("");

[
  .file_names.roots[]
  | (if type == "string" then {path: ., extensions: [], exempt_paths: []}
     else {path: .path, extensions: (.extensions // []), exempt_paths: (.exempt_paths // [])}
     end) as $r
  | ($r.path | rtrimstr("/") | if . == "." or . == "" then "" else . + "/" end) as $prefix
  | {
      path: $r.path,
      extensions: $r.extensions,
      exempt: $r.exempt_paths,
      specs: (if ($r.extensions | length) == 0 then [":(glob)" + $prefix + "**"]
              else $r.extensions | map(":(glob)" + $prefix + "**/*." + any_case) end),
      label: (if ($r.extensions | length) == 0 then $r.path
              else $r.path + " (" + ($r.extensions | map("*." + ascii_downcase) | join(", ")) + ")" end),
      rule_paths: (if ($r.extensions | length) == 0 then [$prefix + "**"]
                   else $r.extensions | map($prefix + "**/*." + any_case) end),
      unsafe: ([$r.path, $r.exempt_paths[]]
               | if any(.[]; test("\n")) then "carries a newline"
                 elif any(.[]; startswith("/") or test("(^|/)\\.\\.(/|$)"))
                   then "leaves the repository (absolute or a .. segment)"
                 else null end)
    }
]
