include "declared-tier" {search: "./"};

def clean: (if . == null then "" else tostring end) | gsub("[\t\n\r]"; " ");

def opt($k): if type == "object" then .[$k] else null end;

def says($want): type == "string" and norm == $want;
def restated_class: opt("class") | says("restated-fact");
def outcome_declared:
  restated_class
  and ((opt("rubric") | opt("unanimous")) == true)
  and (opt("rubric") | opt("verdict") | says("stands"))
  and (opt("review") | opt("verdict") | says("survives"));

[ .findings[]
  | if type != "object" then
      (if stray_verdict then "W" else "U" end) as $kind
      | { kind: $kind, rorder: 3, rule: "", slug: "", file: "", lnum: 0,
          detail: "", raw: (if $kind == "U" then (. | tojson) else "" end) }
    else
  (if (.rule | type) == "string" then .rule else "" end) as $rule
  | ($rule | split("/") | last) as $slug
  | (if (.line | type) == "number" then .line
     elif (.span | opt("start_line") | type) == "number" then .span.start_line
     else 0 end) as $lnum
  | ($rule == "attribution/audit/rule-restated-upstream-fact") as $restated_rule
  | (
      if $slug == "rule-restated-upstream-fact" or restated_class then
        (if $restated_rule and outcome_declared then "R" else "W" end)
      elif withheld_verdict then "W"
      elif $slug == "rule-verbatim-copy" then
        (if declares_confirmed then "R" else "X" end)
      elif $slug == "rule-stamp-expired" or $slug == "rule-trigger-less-stamp" then
        (if own_tier_unreadable then "X" else "R" end)
      else "U"
      end) as $kind
  | {
      kind: $kind,
      rorder: (
        if $slug == "rule-verbatim-copy" then 0
        elif $slug == "rule-stamp-expired" then 1
        elif $slug == "rule-trigger-less-stamp" then 2
        else 3 end),
      rule: $rule,
      slug: $slug,
      file: (.file // ""),
      lnum: $lnum,
      detail: (
        if $slug == "rule-verbatim-copy" then
          "matched span of \(.fingerprint | opt("longest_span_words") // "?") words, containment \(.fingerprint | opt("containment") // "?"), against \(.source | opt("url") // "an unnamed source")"
          + (if (.source | opt("identity") | opt("checked")) == true then " (identity checked)" else "" end)
          + (if (.excerpt // "") != "" then "; excerpt: \(.excerpt)" else "" end)
        elif $slug == "rule-stamp-expired" then
          "stamp \(.stamp_date // "?") exceeds the \(.window_days // "?")-day window by \(.days_over // "?") days"
        elif $slug == "rule-trigger-less-stamp" then
          "stamp \(.stamp_date // "?") on a surface stating no recheck trigger"
        elif $slug == "rule-restated-upstream-fact" then
          "restates a fact an external source owns with no conforming pointer or record; unanimous panel of \(.rubric | opt("samples") | if type == "number" then tostring else "?" end) samples, refutation survived"
          + (.source | opt("url") | if type == "string" then "; source \(.)" else "" end)
          + (.excerpt | if type == "string" and . != "" then "; excerpt: \(.)" else "" end)
        else "" end),
      raw: (if $kind == "U" then (. | tojson) else "" end)
    }
    end
]
| sort_by(.kind, .rorder, .file, .lnum)
| .[]
| [ .kind, .slug, .rule, .file, (.lnum | tostring), .detail, .raw ]
| map(clean) | join("\t")
