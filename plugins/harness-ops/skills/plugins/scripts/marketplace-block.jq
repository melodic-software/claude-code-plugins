include "question-groups" {search: "./"};
def ms($s; $e): (($e | tonumber) - ($s | tonumber)) * 1000;
def dur($s; $e):
  if $s == "" or $e == "" then null else ([0, ((ms($s; $e) | floor) / 1000)] | max) end;
def dur_up($s; $e):
  if $s == "" or $e == "" then null else ([0, ((ms($s; $e) | ceil) / 1000)] | max) end;
. as {$refresh_rc, $refresh_predicted, $refresh_skipped, $project_root, $ir_u, $ir_f, $ir_w, $ir_l,
      $us_u, $us_f, $us_w, $wh, $dg, $moved, $noop_unverified, $install_gap, $inst,
      $enable_gap, $en, $pr, $rec, $deferred, $stopped, $held, $normalize, $cache, $reg_rows,
      $div, $self_updated, $self_update, $extras, $checkout, $pull, $unset_cfg,
      $monitors, $errors, $other_paths, $windows}
| ($windows | map_values(dur(.[0]; .[1]))) as $steps
| dur_up($t_mp_s; $t_mp_e) as $total
| (if $total == null then null
   else [0, ((($total * 1000) - ([$steps[] | select(. != null)] | add // 0) * 1000) | round) / 1000]
        | max end) as $unattributed
| $contract[0].marketplace * ($extras + {name: $name,
 timings: ($steps + {unattributed: $unattributed, total: $total, resolution: $resolution}),
 cli: {calls: $cli_calls, seconds: ($cli_ms / 1000)},
 catalog_last_updated: (if $lastUpdated == "" then null else $lastUpdated end),
 source_checkout: $checkout,
 source_pull: $pull,
 refresh: {rc: $refresh_rc, output: $refresh_out, reason: $refresh_reason, predicted: $refresh_predicted,
           label: $refresh_label,
           skipped: $refresh_skipped},
 project_root: $project_root,
 in_repo: {updated: $ir_u, failed: $ir_f, would_update: $ir_w, live_read: $ir_l},
 user_sweep: {updated: $us_u, failed: $us_f, would_update: $us_w,
              withheld_downgrades: $wh},
 downgraded: $dg,
 moved_during_run: $moved,
 noop_unverified: $noop_unverified,
 install_gap: $install_gap,
 install_offer: (if $stopped == true then $install_gap | install_offer else [] end),
 installed: $inst,
 installed_with_unset_user_config: $unset_cfg,
 install_enable_deferred: $deferred,
 stopped_before_install: $stopped,
 install_held: $held,
 enable_gap: $enable_gap,
 enabled: $en,
 project_enable_rows: $pr,
 other_paths: $other_paths,
 pending_enable: $rec,
 normalize: $normalize,
 cache_content: $cache,
 catalog_regression: (if $reg_interval == "" then null
                      else {interval: $reg_interval, rows: $reg_rows} end),
 divergences: $div,
 self_updated: $self_updated,
 self_update: $self_update,
 updated_with_monitors: $monitors,
 errors: $errors})
