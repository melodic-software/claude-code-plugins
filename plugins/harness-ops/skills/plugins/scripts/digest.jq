include "verdict" {search: "./"};
def ms_sum($a; $b): ((($a * 1000) + ($b * 1000)) | round) / 1000;
def coarser($a; $b):
  ["nanoseconds", "microseconds", "seconds"] as $rungs
  | if ($rungs | index($a)) == null then $b
    elif ($rungs | index($b)) == null then $a
    elif ($rungs | index($a)) > ($rungs | index($b)) then $a
    else $b end;
(([0, (((($t_run_e | tonumber) - ($t_run_s | tonumber)) * 1000 | ceil) / 1000)] | max) as $total
 | {total: $total,
    outside_marketplaces: ([0, ((($total * 1000)
                                 - ([$marketplaces[].timings.total | numbers] | add // 0) * 1000)
                                | round) / 1000] | max),
    resolution: $resolution}) as $this
| (if $first == null then $this
   else {total: ms_sum($first.total; $this.total),
         outside_marketplaces: (if $first.outside_marketplaces == null then $this.outside_marketplaces
                                else ms_sum($first.outside_marketplaces; $this.outside_marketplaces) end),
         resolution: coarser($first.resolution; $this.resolution),
         passes: [{pass: "first"} + $first, {pass: "only_install"} + $this]}
   end) as $timings
| $contract[0].run * {run_dir: $run_dir, cwd: $cwd, home: (if $home == "" then null else $home end),
   mode: $mode, cli_version: (if $cli_version == "" then null else $cli_version end),
   allow_downgrade: $allow_downgrade,
   install_new: $install_new,
   install_new_invalid: (if $install_new_invalid == "" then null else $install_new_invalid end),
   source_pull: $source_pull,
   source_pull_invalid: (if $source_pull_invalid == "" then null else $source_pull_invalid end),
   quiet_auto_update: $quiet_auto_update,
   timings: $timings,
   marketplaces: $marketplaces, errors: $errors}
| with_verdict
