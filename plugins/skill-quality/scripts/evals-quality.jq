input_filename as $f |
def items: ((.expectations // []) + (.assertions // []));
def caseref: if .name then "case \(.name) (id=\(.id))" else "case id=\(.id)" end;
def sole_criterion: select(.expectations == null and .assertions == null);
def criteria: (items[]? | select(type == "string")), (.expected_output // empty);
def prose_paths:
  ((.prompt // "") + "\n" + (.expected_output // "")) as $t
  | [$t | scan($prose_path)] | unique[];
(.evals // []) as $cases |
($cases | group_by(.id | tostring) | .[] | select(length > 1)
  | "FAIL" + $u + "\($f): duplicate case id \(.[0].id | tostring) used by \(length) cases (Q1)"),
($cases | map(select(.name)) | group_by(.name) | .[] | select(length > 1)
  | "FAIL" + $u + "\($f): duplicate case name \(.[0].name) used by \(length) cases (Q2)"),
($cases[] | caseref as $c | items[]?
  | select((type == "string" and (gsub("[[:space:]]+"; "") == ""))
           or type == "null"
           or ((type == "array" or type == "object") and length == 0))
  | "FAIL" + $u + "\($f): \($c): empty or non-gradeable expectations/assertions item (empty/whitespace string, null, or empty container) — an empty criterion cannot be graded (Q3)"),
($cases[] | sole_criterion
  | select((.expected_output // "") | (length > 0) and (gsub("[[:space:]]"; "") == ""))
  | caseref as $c
  | "FAIL" + $u + "\($f): \($c): whitespace-only expected_output is the sole grading criterion — it cannot be graded (Q3)"),
($cases[] | caseref as $c | .files[]?
  | "FILE" + $u + "\($f)" + $u + "\($c)" + $u + "\(.)"),
($cases[] | select((.files // []) | length == 0) | select(.narration != true)
  | caseref as $c | prose_paths as $p
  | "PROSE" + $u + "\($f)" + $u + "\($c)" + $u + "\($p)"),
($cases[] | select(.expectations != null and .assertions != null) | caseref as $c
  | "WARN" + $u + "\($f): \($c): carries BOTH expectations and assertions — the fields are equivalent alternatives; pick one (Q5)"),
($cases | group_by([.prompt, (.files // [])]) | .[] | select(length > 1)
  | "WARN" + $u + "\($f): cases \(map(.id | tostring) | join(", ")) share an identical prompt and files — distinguishable only by criteria or out-of-band context; confirm the duplication is intentional (Q6)"),
($cases[] | caseref as $c | criteria
  | select(test($vague; "i"))
  | "WARN" + $u + "\($f): \($c): vague criterion \"\(.)\" — state what a grader must find, not that the output is good (Q7)"),
($cases[] | caseref as $c | criteria
  | select(test($vague; "i") | not)
  | select(test($evaluative; "i"))
  | "WARN" + $u + "\($f): \($c): criterion leaves \"\(match($evaluative; "i").string | ascii_downcase)\" undefined, so name what a grader must find (Q10)"),
($cases[] | sole_criterion
  | select((.expected_output // "") | (gsub("[[:space:]]"; "") != "") or . == "")
  | ((.expected_output // "") | gsub("^[[:space:]]+|[[:space:]]+$"; "") | length) as $len
  | select($len < $min) | caseref as $c
  | "WARN" + $u + "\($f): \($c): sole grading criterion is a \($len)-char expected_output (min \($min)) — too thin to guide a grader (Q8)"),
(if ($cases | length) > 0 and
    ([$cases[] | [(.name // ""), .prompt, (.expected_output // ""),
                  (items | map(tostring) | join(" "))] | join(" ")]
     | any(test($neg; "i")) | not)
 then "WARN" + $u + "\($f): no case exhibits refusal/guardrail or anti-pattern language — the rich form aims for at least one of each (lexical check; verify by reading the set) (Q9)"
 else empty end),
($cases[] | select(.difficulty == "hard" and ((.why_hard // "") | gsub("[[:space:]]"; "") == ""))
  | caseref as $c
  | "WARN" + $u + "\($f): \($c): marked difficulty: hard with no why_hard — say why a person judged it hard (Q11)")
