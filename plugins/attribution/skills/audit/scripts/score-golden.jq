def overlaps($e; $a):
  ($e.span.start_line) as $es | (($e.span.end_line) // ($e.span.start_line)) as $ee
  | ($a.span.start_line) as $as | (($a.span.end_line) // ($a.span.start_line)) as $ae
  | if $es == null or $as == null then true else ($es <= $ae) and ($as <= $ee) end;

def matched($e; $a): ($e.class == $a.class) and overlaps($e; $a);

def has_match($ef): . as $a | [$ef[] | select(matched(.; $a))] | length > 0;

def tally($k): [.[] | .[$k]] | add // 0;

def ratio($n; $d): if $d == 0 then null else ($n / $d) end;

def confusion:
  {tp: tally("tp"), fp: tally("fp"), fn: tally("fn"), tn: tally("tn")}
  | . + {precision: ratio(.tp; .tp + .fp), recall: ratio(.tp; .tp + .fn)};

def declined_group($reason; $cases):
  if ($cases | length) > 0 then {reason: $reason, count: ($cases | length), cases: $cases} else empty end;

([inputs] | add) as $expected | ($actual[0] // {}) as $act
| ($act.findings // []) as $af
| ($act.cases_run // null) as $run
| ($run != null) as $covdecl
| ($af | map(select(.case != null)) | group_by(.case)
        | map({key: .[0].case, value: .}) | from_entries) as $byc
| ($expected | keys) as $ids

| [ $ids[]
    | . as $id
    | $expected[$id] as $e
    | (($e.findings) // []) as $ef
    | ((($e.negatives) == true) or (($ef | length) == 0)) as $isneg
    | (if $isneg then "negative" else ((($ef[0]).class) // "unclassified") end) as $cls
    | (($byc[$id]) // []) as $aa
    | (if $covdecl and ((($run | any(. == $id))) | not)
       then "declined" else "scored" end) as $state
    | ([$aa[] | select(has_match($ef))]) as $hit
    | ([$aa[] | select(has_match($ef) | not)]) as $miss
    | {
        case: $id,
        class: $cls,
        state: $state,
        tp: (if $state == "scored" and ($hit | length) > 0 then 1 else 0 end),
        fn: (if $state == "scored" and ($isneg | not) and ($hit | length) == 0 then 1 else 0 end),
        fp: (if $state == "scored" and ($miss | length) > 0 then 1 else 0 end),
        tn: (if $state == "scored" and $isneg and (($aa | length) == 0) then 1 else 0 end)
      }
    | . + { verdict: (
        if .state == "declined" then "declined"
        else (. as $c | ["tp", "fn", "fp", "tn"] | map(select($c[.] == 1)) | join("+"))
        end) }
  ] as $cases

| ([$cases[] | select(.state == "scored")]) as $scored

| ([$cases[] | select(.state == "declined") | .case]) as $notrun
| ([$af[] | .case // "(unnamed)"] | unique
   | map(. as $c | select(($ids | index($c)) == null))) as $stray

| {
    golden: $golden,
    cases: ($cases | length),
    coverage_declared: $covdecl,
    gates: $gates,
    overall: ({scored: ($scored | length)} + ($scored | confusion)),
    by_class: (
      $scored | group_by(.class) | map(
        length as $n
        | confusion as $m
        | {class: .[0].class, n: $n} + $m + {
            meets_precision_bar: (if $m.precision == null then null else ($m.precision >= $gates.fix_precision_bar) end),
            meets_recall_floor: (if $m.recall == null then null else ($m.recall >= $gates.report_recall_floor) end),
            gate: (if $n >= $gates.min_n_per_class
                   then "binding"
                   else "report-only (n=\($n) below min_n_per_class=\($gates.min_n_per_class))"
                   end)
          })
    ),
    by_case: $cases,
    declined: [
      declined_group("case not scored by this run (absent from cases_run)"; $notrun),
      declined_group("finding for a case not in the golden set"; $stray),
      declined_group("expected.json is not valid JSON"; $malformed)
    ]
  }
