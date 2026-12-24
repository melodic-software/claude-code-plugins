($traced_arr[0]) as $traced
| ($unchecked_arr[0]) as $unchecked
| ($current_arr[0]) as $current
| def merge_suite($prev_entry; $new_gaps; $keep_all_prev):
    (
      (if $keep_all_prev then ($prev_entry.gaps // [])
       else [($prev_entry.gaps // [])[] | select($unchecked[.file] == true)] end)
      + ($new_gaps // [])
    )
    | unique_by(.file)
    | sort_by(.file);

($shard == "0/1" and ($has_incomplete | not) and ($has_unchecked | not)) as $full_complete
| (
    reduce ((.suites // {}) | to_entries[]) as $e ({};
      if $traced[$e.key] == true then
        (merge_suite($e.value; ($current[$e.key] // []); false)) as $merged
        | if ($merged | length) > 0 then
            .[$e.key] = {commit: $commit, run_url: $run_url, shard: $shard, gaps: $merged}
          else . end
      elif $full_complete then
        .
      elif (($current[$e.key] // []) | length) > 0 then
        .[$e.key] = {
          commit: $commit,
          run_url: $run_url,
          shard: $shard,
          gaps: merge_suite($e.value; $current[$e.key]; true)
        }
      else
        .[$e.key] = $e.value
      end
    )
    | reduce ($current | to_entries[]) as $e (.;
        if (.[$e.key] == null) and (($e.value | length) > 0) then
          .[$e.key] = {
            commit: $commit,
            run_url: $run_url,
            shard: $shard,
            gaps: ($e.value | unique_by(.file) | sort_by(.file))
          }
        else . end
      )
  ) as $next_suites
| {
    suites: $next_suites,
    overflow: (if $full_complete then false else (.overflow == true) end)
  }
