def fallback: error("fallback");
def canon:
  if type == "object" then to_entries | sort_by(.key) | map(.value |= canon) | from_entries
  elif type == "array" then map(canon)
  else . end;
def manifest:
  if . == null then ["", ""]
  else fromjson
    | if type != "object" then fallback else . end
    | (.version // "") as $v
    | if ($v | type) != "string" or ($v | contains("\u0000")) then fallback else . end
    | [($v | sub("\n+$"; "")), (del(.version) | canon | tojson)]
  end;
reduce inputs as $l ({need: 0, buf: "", docs: []};
  if ($l | contains("�")) then fallback
  elif .need > 0 then
    .buf += $l + "\n"
    | .need -= (($l | utf8bytelength) + 1)
    | if .need < 0 then fallback
      elif .need == 0 then .docs += [.buf[:-1]] | .buf = ""
      else . end
  elif ($l | test("^[0-9a-f]+ blob [0-9]+$")) then .need = (($l | split(" ")[2] | tonumber) + 1)
  elif ($l | endswith(" missing")) then .docs += [null]
  else fallback end)
| if .need != 0 or (.docs | length) != 2 * $n then fallback else .docs end
| . as $docs
| (range(0; $n) as $i
    | ($docs[2 * $i] | manifest) as $a | ($docs[2 * $i + 1] | manifest) as $b
    | "\($a[0] != $b[0]) \($a[1] != $b[1])"),
  "ok"
