def vf:
  (length <= 100)
  and (test("(^|[^A-Za-z0-9])(sk-|sk_|ghp_|gho_|ghs_|ghu_|github_pat_|xox[abprs]-|aiza|eyj|glpat-)"; "i") | not)
  and (test("(^|[^A-Za-z0-9])(AKIA|ASIA)") | not)
  and (test("[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}") | not)
  and (sub("#[0-9a-f]{40}$"; "") | sub("@sha256:[0-9a-f]{64}$"; "") | test("[0-9a-fA-F]{32,}") | not)
  and ([splits("[/@:=#._\\[\\] -]")
        | select((test("^([0-9a-f]{64}|[0-9a-f]{40})$") | not) and length >= 6
                 and ([scan("[0-9]")] | length) >= 2 and ([scan("[A-Za-z]")] | length) >= 2)]
       | length) < 3
  and ([splits("[/@:=#._\\[\\] -]")]
       | all(.[]; test("^([0-9a-f]{64}|[0-9a-f]{40})$")
                  or (length <= 40
                      and (length < 20 or ([scan("[0-9]")] | length) < 3 or ([scan("[A-Za-z]")] | length) < 3))));
