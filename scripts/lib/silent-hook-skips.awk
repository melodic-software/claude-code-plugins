function is_visible(l) {
  return l ~ /hook::emit_skip_notice/ || l ~ /hook::emit_system_message/ ||
    l ~ /hook::notice_once/ || l ~ /hook::require(_jq_blocking| jq)/
}
function flag_open_block() {
  if (in_block && block_skips && !block_visible)
    emit(file, block_start, block_tool, "silent block skip: unterminated `if ! command -v` block reaches exit/return 0 with no visible notice")
}
function reset_file() {
  in_block = 0; depth = 0
  block_visible = 0; block_skips = 0; block_start = 0; block_tool = ""
}
FNR == 1 {
  if (NR > 1) flag_open_block()
  file = FILENAME
  reset_file()
}
{
  line = $0

  if (in_block) {
    if (line ~ /^[[:space:]]*if[[:space:]]/) depth++
    if (line ~ /^[[:space:]]*fi([[:space:]]*(#.*)?)?$/) depth--
    if (is_visible(line)) block_visible = 1
    if (line ~ /(^|[[:space:]])(exit|return)[[:space:]]+0([[:space:]]|$|;)/) block_skips = 1
    if (depth == 0) {
      if (block_skips && !block_visible)
        emit(FILENAME, block_start, block_tool, "silent block skip: `if ! command -v ...` reaches exit/return 0 with no visible notice")
      in_block = 0
    }
    next
  }

  if (line ~ /^[[:space:]]*(el)?if[[:space:]]+!.*command -v/) {
    in_block = 1; depth = 1; block_start = FNR
    block_visible = is_visible(line)
    block_tool = guarded_tool(line)
    block_skips = 0
    next
  }

  if (line ~ /command -v/ &&
    (line ~ /\|\|[[:space:]]*exit[[:space:]]+0/ ||
      line ~ /\|\|[[:space:]]*return[[:space:]]+0/ ||
      line ~ /\|\|[[:space:]]*[A-Za-z_][A-Za-z0-9_:]*[Ss]kip/)) {
    if (!is_visible(line))
      emit(FILENAME, FNR, guarded_tool(line), "silent skip: `command -v ... ||` quiet skip with no visible notice")
  }
}
END {
  flag_open_block()
}
