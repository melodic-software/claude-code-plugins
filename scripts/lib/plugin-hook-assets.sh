# shellcheck shell=bash

plugin_hook_assets::list() {
  jq -js '
    if length != 1 or (.[0].entries | type) != "array" then error("invalid hook entries")
    else .[0].entries[] end
    | if type != "object" then error("invalid hook entry")
      elif has("assets") | not then empty
      elif (.assets | type) != "array" then error("invalid hook assets")
      else .assets[] end
    | if type != "string" or length == 0 or index("\u0000")
         or test("^([/\\\\]|[A-Za-z]:)|(^|[/\\\\])\\.\\.([/\\\\]|$)")
      then error("invalid hook asset path")
      else ., "\u0000" end
  ' "$1"
}
