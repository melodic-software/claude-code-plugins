def all_rows:
  [.suites | to_entries | sort_by(.key)[] | .key as $su | .value as $v | $v.gaps[]
    | {suite: $su, shard: $v.shard, commit: $v.commit, run_url: $v.run_url, file: .file, verdict: .verdict}];
(all_rows) as $rows
| ($rows | length) as $total
| ($rows[:$display_max]) as $shown
| ($total - ($shown | length)) as $display_omitted
| ($rows[:$state_max]) as $stored_rows
| ($total - ($stored_rows | length)) as $state_omitted
| ((.overflow == true) or ($state_omitted > 0)) as $persisted_overflow
| (reduce $stored_rows[] as $r ({};
    .[$r.suite] = {
      commit: $r.commit,
      run_url: $r.run_url,
      shard: $r.shard,
      gaps: ((.[$r.suite].gaps // []) + [{file: $r.file, verdict: $r.verdict}])
    }
  )) as $persisted_suites
| "\($marker)\n\n"
+ "## Context\n\n"
+ "The daily `Maintenance Audit Test Selection` workflow found undeclared suite file reads (selection gaps). "
+ "Tracked per suite so each scheduled shard updates only suites it actually traced and verified; "
+ "this issue closes automatically once every tracked suite reports zero gaps.\n\n"
+ "Latest update: shard `\($updated_shard)` at `\($updated_commit)`"
+ (if ($updated_run | length) > 0 then " (\($updated_run))" else "" end)
+ ": **\($total) gap(s)** across **\(.suites | length) suite(s)**.\n\n"
+ (if ($shown | length) > 0 then
    "| suite | file it read | selector on that file | last seen |\n| --- | --- | --- | --- |\n"
    + ([$shown[] |
        "| `\(.suite)` | `\(.file)` | \(.verdict) | `\(.shard)` (`\(.commit)`)"
        + (if ((.run_url // "") | length) > 0 then " [run](\(.run_url))" else "" end)
        + " |"
      ] | join("\n"))
  elif $total > 0 then
    "_Table rows omitted to stay under the issue body limit; tracked state remains persisted below and in workflow artifacts._"
  else
    "_No stored rows remain, but an earlier run overflowed the issue body limit; run a complete `0/1` audit with no budget skips to verify all suites clean and close this rollup._"
  end)
+ (if $display_omitted > 0 then "\n\n_+\($display_omitted) more gap(s) omitted from the table above to stay under the issue body limit._" else "" end)
+ (if $persisted_overflow then "\n\n_Note: gap tracking overflowed the body limit on a run; auto-close is paused until a complete `0/1` audit passes with zero budget skips._" else "" end)
+ "\n\n## Proposed work\n\n"
+ "Declare each genuine dependency in a leading `# test-scope: <glob>...` (or `// test-scope:`) header comment on the suite (rule R8; run `scripts/affected-tests.sh --help`), "
+ "or fix the test if it mutated a tracked file during parallel runs.\n\n"
+ "## Acceptance criteria\n\n"
+ "- [ ] Every suite listed above passes the test-selection audit with zero undeclared file reads so this rollup closes automatically.\n\n"
+ "## References\n\n"
+ "- Rule R8 (`# test-scope:` header): run `scripts/affected-tests.sh --help`\n"
+ (if ($updated_run | length) > 0 then "- Latest run: \($updated_run)\n" else "" end)
+ "\n\($state_prefix)\({suites: $persisted_suites, overflow: $persisted_overflow} | tojson)\($state_suffix)\n"
