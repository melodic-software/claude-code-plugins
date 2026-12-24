# GENERATED from lib/automation-conventions-query.jq by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
def absent: "" | halt_error(4);
def malformed: "" | halt_error(5);
def unusable: "" | halt_error(6);
def misplaced: "" | halt_error(7);
def is_number_or_boolean: type == "number" or type == "boolean";
def is_one_line:
  is_number_or_boolean or (type == "string" and (explode | all(. > 31 and (. < 127 or . > 159))));
def is_usable:
  if $mode == "lines" then type == "array" and all(is_one_line) else is_one_line and . != "" end;

($mode == "line" or $mode == "lines") as $strict
| if $strict and (length != 1 or (.[0] | type) != "object") then malformed
elif length == 0 then absent
elif length != 1 then malformed
else
  (reduce ($key_path | split("."))[] as $key (.[0];
    if type == "object" then .[$key] elif $strict and . != null then misplaced else null end
  )) as $value
  | if $strict and $value != null and ($value | is_usable | not) then unusable
    elif $mode == "list" or $mode == "lines" then
      if ($value | type) != "array" then absent
      elif ($value | all(type == "string" or is_number_or_boolean)) | not then malformed
      else $value[] | tostring | select(length > 0)
      end
    elif ($value | type) == "string" and ($value | length) > 0 then $value
    elif $value | is_number_or_boolean then $value | tostring
    else absent
    end
end
