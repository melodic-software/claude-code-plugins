def ident: test("^[1-9][0-9]*$");
[inputs | select(startswith("models.issue-status.")) | split("\t")
  | {key: (.[0] | ltrimstr("models.issue-status.")), value: (.[1:] | join("\t"))}] as $rows
| ([$rows[] | select(.key == "field-id") | .value] | first // "") as $field
| ([$rows[] | select(.key == "ready-state") | .value] | first // "") as $ready_set
| (if $ready_set == "" then $default_ready else $ready_set end) as $ready
| [$rows[] | select(.key | startswith("options.")) | {id: (.key | ltrimstr("options.")), state: .value}] as $options
| any($rows[]; .key == "bot-setters" or (.key | startswith("bot-setters."))) as $explicit
| [$rows[] | select(.key | startswith("bot-setters.")) | .key |= ltrimstr("bot-setters.")] as $setter_rows
| (($setter_rows | length) / 2 | floor) as $count
| [range($count) as $i | {id: ($setter_rows[] | select(.key == "\($i).id") | .value),
    login: ($setter_rows[] | select(.key == "\($i).login") | .value)}] as $setters
| if ($field | ident | not) then {error: "field-id \($field | tojson) is not an id"}
  elif ($options | length) == 0 or any($options[]; (.id | ident | not) or .state == "")
  then {error: "options must map option ids to states"}
  elif ($options | map(.state) | unique | length) != ($options | length)
  then {error: "options map two option ids to one state"}
  elif ($setter_rows | map(.key) | sort) != ([range($count) | "\(.).id", "\(.).login"] | sort)
    or ($setters | length) != $count or any($setters[]; .login == "" or (.id | ident | not))
  then {error: "bot-setters is not a list of {id, login}"}
  elif $ready_set != "" and ([$options[].state] | index($ready_set) | not)
  then {error: "ready-state names a state no option maps"}
  else {
    field: $field,
    states: ($options | map(.state)),
    ready: $ready,
    people: [$actors[] | select(.kind == "human" or .login == $lanes) | .id],
    bots: (if $explicit then [$setters[] | (.id | tonumber) as $id | .login as $login
        | select(($id == $bot_id and $login == $bot_login)
            or any($actors[]; .kind == "bot" and .id == $id and .login == $login)) | $id]
      else [$bot_id] + [$actors[] | select(.kind == "bot" and (.login | type) == "string"
        and (.login | startswith("melodic-")) and .login != $lanes_bot) | .id] end)
  } end
