def nz: type == "string" and test("[^[:space:]]");
def locs:
  ((.machine.facts // []) | to_entries[] | {w: "machine.facts[\(.key)]", r: .value}),
  ((.machine.options // []) | to_entries[] | {w: "machine.options[\(.key)]", r: .value}),
  ((.domains // {}) | to_entries[] | .key as $d | .value
    | (((.identity // {}) | to_entries[] | {w: "domains[\($d)].identity.\(.key)", r: .value}),
       ((.facts // []) | to_entries[] | {w: "domains[\($d)].facts[\(.key)]", r: .value}),
       ((.options // []) | to_entries[] | {w: "domains[\($d)].options[\(.key)]", r: .value})));
def shape:
  if (.machine | type) != "object" then "machine must be an object"
  elif ((.machine.facts // []) | type) != "array" or ((.machine.options // []) | type) != "array" then "machine.facts and machine.options must be arrays"
  else empty end,
  if (.domains | type) != "object" then "domains must be an object"
  else (.domains | to_entries[]
    | if (.value | type) != "object" then "domains[\(.key)] must be an object"
      elif .value.tree != .key then "domains[\(.key)].tree must equal its key"
      elif ((.value.facts // []) | type) != "array" or ((.value.options // []) | type) != "array" or ((.value.identity // {}) | type) != "object"
        then "domains[\(.key)]: facts and options must be arrays and identity an object"
      else empty end) end;
def rp:
  .w as $w | .r as $r
  | if ($r | type) != "object" then "\($w): not a record"
    else [
      (if ($r.key | nz | not) then "has no key" else empty end),
      (if (["set", "default-verified", "default-unexamined", "blocked"] | index($r.verdict)) == null
        then "verdict must be one of set, default-verified, default-unexamined, blocked" else empty end),
      (if $r.verdict == "default-unexamined" then
        (if ($r.skipped_because | nz | not) then "default-unexamined requires skipped_because" else empty end),
        (if ($r.observed_by // "") != "" then "default-unexamined claims no observation, so it must not carry observed_by" else empty end)
      else
        (if ($r.observed_by | nz | not) then "has no observed_by" else empty end),
        (if (["observed", "reproduced"] | index($r.mode)) == null then "mode must be observed or reproduced" else empty end),
        (if $r.verdict == "default-verified" and ($r.observation | nz | not) then "default-verified requires an observation" else empty end),
        (if $r.verdict == "set" and ($r.supplied_by | nz | not) then "set requires supplied_by" else empty end),
        (if $r.verdict == "blocked" and ($r.guard | nz | not) then "blocked requires guard" else empty end)
      end),
      (if ($r.key | type) == "string" and ($r.key | test($cred; "i")) then "key names a credential" else empty end),
      ($r | .. | strings | select(test($val)) | "holds what looks like a credential")
    ] | .[] | "\($w): \(.)" end;
def dupkeys($w): map(select(type == "object") | .key) | group_by(.) | map(select(length > 1)) | .[] | "\($w): duplicate key \(.[0])";
if type != "object" then "document must be an object"
else ([shape] as $s
  | if ($s | length) > 0 then $s[]
    else (locs | rp),
         ((.machine.facts // []) | dupkeys("machine.facts")),
         ((.machine.options // []) | dupkeys("machine.options")),
         ((.domains // {}) | to_entries[] | .key as $d
           | ((.value.facts // []) | dupkeys("domains[\($d)].facts")),
             ((.value.options // []) | dupkeys("domains[\($d)].options")))
    end) end
