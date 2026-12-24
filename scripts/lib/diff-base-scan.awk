function flush_step(    i) {
  if (!in_step) return
  for (i = 1; i <= n_base_ref; i++) {
    if (!step_is_resolver) {
      printf "%s:%d: BASE_REF env binding outside resolve-diff-base action; use needs.select-tests.outputs.lane_base\n", rel, base_ref_lines[i]
    }
  }
  n_base_ref = 0
  step_is_resolver = 0
  step_indent = -1
}
function leading_spaces(s,    t) {
  t = s
  sub(/[^ ].*$/, "", t)
  return length(t)
}
{
  line = $0
  if (line ~ /^[[:space:]]*#/) next
  if (!is_action && line ~ /^ {6}- /) {
    flush_step()
    in_step = 1
    step_indent = 6
  } else if (is_action && line ~ /^ {2,4}- /) {
    flush_step()
    in_step = 1
    step_indent = leading_spaces(line)
  } else if ((!is_action && line ~ /^ {2}[A-Za-z0-9_-]+:[[:space:]]*$/) || (is_action && line ~ /^(| {2})[A-Za-z0-9_-]+:[[:space:]]*$/)) {
    flush_step()
    in_step = 0
  }
  if (in_step && line ~ /uses:[[:space:]]*melodic-software\/ci-workflows\/\.github\/actions\/resolve-diff-base@/) {
    step_is_resolver = 1
  }
  if (line ~ /origin\/\$(\{)?BASE_REF([^A-Za-z0-9_]|$)/ || line ~ /origin\/\$\{\{[[:space:]]*github\.base_ref([^A-Za-z0-9_]|$)/) {
    printf "%s:%d: direct origin/$BASE_REF or origin/${{ github.base_ref }} use; read needs.select-tests.outputs.lane_base instead\n", rel, NR
  }
  if (in_step && step_indent >= 0 && line ~ /^ +BASE_REF:[[:space:]]/ && leading_spaces(line) == step_indent + 4) {
    n_base_ref++
    base_ref_lines[n_base_ref] = NR
  }
}
END { flush_step() }
