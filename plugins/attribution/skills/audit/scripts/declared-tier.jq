def key_slot($k):
  if type == "object" then
    to_entries[] | select(.key | ascii_downcase == $k) | .value
  else empty end;
def tier_slot: key_slot("tier");
def verdict_slot: key_slot("verdict");
def norm:
  ascii_downcase
  | gsub("[\\p{Default_Ignorable_Code_Point}\\p{Cf}]"; "")
  | gsub("[\\p{Pd}\\x{2212}]"; "-")
  | sub("^[[:space:][:cntrl:]\\p{Z}]+"; "")
  | sub("[[:space:][:cntrl:]\\p{Z}]+$"; "");
def names_in:
  [ .[] | .. | (strings, (objects | keys[])) | norm ];
def is_verdict_name:
  . == "vendored-snapshot" or . == "source-fetched-similar" or . == "llm-suspected"
  or . == "not-found" or . == "source-not-identified";
def is_neutral_name:
  . == "not-found" or . == "source-not-identified";
def is_tier_name:
  is_verdict_name or . == "fingerprint-confirmed";
def narrow($inner; $whole):
  if ($inner | names_in | any(is_tier_name)) then $inner else $whole end;
def verdict_declared:
  verdict_slot | . as $v | narrow([ tier_slot ]; [ $v ]);
def declared_tiers:
  . as $rec | narrow([ tier_slot ]; [ $rec | verdict_declared ] | add // []);
def declared_names:
  declared_tiers | names_in;
def withheld_verdict:
  declared_names | any(is_verdict_name);
def declares_not_found:
  declared_names | any(is_neutral_name);
def declares_confirmed:
  declared_names | index("fingerprint-confirmed") != null;
def own_tier_unreadable:
  ([ tier_slot ] | names_in) as $own
  | ($own | length) > 0 and ($own | any(is_tier_name) | not);
def searched_here: key_slot("searched");
def searched_slots:
  [ searched_here,
    (tier_slot | .. | objects | searched_here),
    (verdict_slot | .. | objects | searched_here),
    null ]
  | map(if type == "array" then length else 0 end);
def stray_verdict:
  [ . ] | names_in | any(is_verdict_name);
