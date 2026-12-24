def render: map(if type == "number" then "[" + tostring + "]" else "." + . end) | join("");
def flat: gsub("[\r\n\t\u001f]"; " ");
def hook_rows($file; $doc; $prefix):
  ([[]] + [$doc | paths(objects)])[] as $p
  | ($doc | getpath($p)) as $o
  | select(($o | type) == "object")
  | select(($o.command | type) == "string")
  | ($o | has("args")) as $exec
  | ($exec and (($o.args | type) == "array")) as $array
  | ["H", $file, $prefix + ($p | render),
     (if $exec then "exec" else "shell" end),
     (if $array then "array" elif $exec then "other" else "none" end),
     $o.command,
     ([$o.command] + (if $array then $o.args | map(tostring) else [] end) | join(" "))]
  | map(flat) | join("\u001f");

input_filename as $file
| if $mode == "file" then hook_rows($file; .; "")
  else
    def inline($doc; $at):
      if $mode == "rows" then hook_rows($file; $doc; $at | render)
      else ["I", $file, ($at | tojson)] | join("\u001f") end;
    def pointed($rel): ["P", $file, ($rel | flat)] | join("\u001f");
    .hooks as $h
    | if ($h | type) == "object" then inline($h; ["hooks"])
      elif ($h | type) == "string" then pointed($h)
      elif ($h | type) == "array" then
        $h | to_entries[]
        | if (.value | type) == "string" then pointed(.value)
          elif (.value | type) == "object" then inline(.value; ["hooks", .key])
          else empty end
      else empty end
  end
