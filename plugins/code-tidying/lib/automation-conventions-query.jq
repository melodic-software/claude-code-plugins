def absent: "" | halt_error(4);
def malformed: "" | halt_error(5);
def is_number_or_boolean: type == "number" or type == "boolean";

if length == 0 then absent
elif length != 1 then malformed
else
  (reduce ($key_path | split("."))[] as $key (.[0];
    if type == "object" and has($key) then .[$key] else null end
  )) as $value
  | if $mode == "list" then
      if ($value | type) != "array" then absent
      elif ($value | all(type == "string" or is_number_or_boolean)) | not then malformed
      else $value[] | tostring | select(length > 0)
      end
    elif ($value | type) == "string" and ($value | length) > 0 then $value
    elif $value | is_number_or_boolean then $value | tostring
    else absent
    end
end
