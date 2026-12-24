def trim: sub("^[[:space:]]+"; "") | sub("[[:space:]]+$"; "");

def bullets($heading; $items):
  if ($items | length) > 0 then [$heading] + ($items | map("- " + trim)) else [] end;
def render($e):
  ($e.why | trim) as $why
  | [ "\($e.label | trim):" ]
    + bullets("COVERED:"; $e.covered)
    + bullets("NOT COVERED:"; $e.not)
    + (if $why != "" then ["Why: " + $why] else [] end)
  | join("\n");
def flush: if .current != null then .entries += [.current] else . end;

reduce (inputs | select(test("[^[:space:]]"))) as $line (
    {section: null, current: null, entries: []};
    ($line | capture("^[[:space:]]*(?<key>section|label|covered|not|why)[[:space:]]+(?<value>.*)$") // null) as $rec
    | if $rec == null then .
      elif $rec.key == "section" then
        flush
        | .section = ($rec.value | trim)
        | .current = null
      elif $rec.key == "label" then
        flush
        | .current = {section: .section, label: $rec.value, covered: [], not: [], why: ""}
      elif .current == null then .
      elif $rec.key == "covered" then .current.covered += [$rec.value]
      elif $rec.key == "not" then .current.not += [$rec.value]
      else .current.why = $rec.value
      end
  )
| flush
| .entries
| map(select(.section != null and (.label | test("[^[:space:]]"))))
| (map(select(.section | IN("environment", "allow", "soft_deny", "hard_deny") | not))
   | map(.section) | unique) as $unknown
| (if ($unknown | length) > 0 then
     ("draft-automode-block.sh: unknown section(s): " + ($unknown | join(", "))
      + " -- the classifier reads only environment, allow, soft_deny and hard_deny. Nothing was drafted; fix the section name and rerun."
      | halt_error(2))
   else . end)
| group_by(.section)
| map({
    key: .[0].section,
    value: (["$defaults"] + map(render(.)))
  })
| from_entries
