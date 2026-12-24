.file_names as $f
| [
    (if ($f.roots | type) != "array" or ($f.roots | length) == 0
       then "roots must be a non-empty array" else empty end),
    (if ($f.roots | type) == "array" and ($f.roots | map(select(
           type != "string" and
           (type != "object"
            or (keys - ["path", "extensions", "exempt_paths"]) != []
            or (.path | type) != "string"
            or ((.extensions // []) | type != "array" or any(.[]; type != "string" or (test("^[A-Za-z0-9]+$") | not)))
            or ((.exempt_paths // []) | type != "array" or any(.[]; type != "string"))))) | length) > 0
       then "roots must hold strings or {path, extensions, exempt_paths} objects, extensions of letters and digits" else empty end),
    (if ($f.roots | type) == "array" and any($f.roots[];
           [if type == "string" then . elif type == "object" then .path, (.exempt_paths // [])[] else empty end]
           | any(.[]; type == "string" and (test("\n") or startswith("/") or test("(^|/)\\.\\.(/|$)"))))
       then "a root path or exempt_paths entry must stay inside the repository: no newline, absolute path or .. segment" else empty end),
    (if ($f.rule | type) != "string" then "rule must be a string" else empty end),
    (if ($f.regex | type) != "string" then "regex must be a string" else empty end),
    (["exempt_basenames","exempt_paths","exempt_extensions","sweep_exclude","sweep_exclude_sites"][]
      | . as $k
      | if ($f[$k] | type) != "array" then "\($k) must be an array" else empty end),
    (if ($f.tiers | type) != "array" then "tiers must be an array" else empty end),
    (if ($f.generated | type) != "array" then "generated must be an array" else empty end),
    (if ($f.redirect_map != null and ($f.redirect_map | type) != "string")
       then "redirect_map must be null or a string" else empty end)
  ]
| .[]
