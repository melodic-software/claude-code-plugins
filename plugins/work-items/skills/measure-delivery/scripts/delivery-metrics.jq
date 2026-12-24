def records: split("\u0000") | map(select(length > 0) | split("\u001f"));
def median: sort | length as $n
  | if $n == 0 then null
    elif $n % 2 == 1 then .[($n - 1) / 2]
    else (.[$n / 2 - 1] + .[$n / 2]) / 2 end;
def hours: if . == null then null else (. / 36 | round) / 100 end;
def ratio($part; $whole): if $whole == 0 then null else ($part / $whole * 10000 | round) / 10000 end;
def pct($r): if $r == null then "n/a" else "\(($r * 1000 | round) / 10)%" end;
def period:
  if $bucket == "week"
  then (345600 + (((. - 345600) / 604800) | floor) * 604800) | todate | .[0:10]
  else todate | .[0:7] end;
def stats: {
  deployments: length,
  change_lead_time_hours_median: (map(.lead) | median | hours),
  squash_same_timestamp_share: ratio(map(select(.same_ts)) | length; length),
  failed_deployments: (map(select(.failed)) | length),
  change_fail_rate: ratio(map(select(.failed)) | length; length),
  failed_deployment_recovery_time_hours_median:
    (map(select(.recovery != null) | .recovery) | median | hours),
  rework_deployments: (map(select(.rework)) | length),
  deployment_rework_rate: ratio(map(select(.rework)) | length; length),
  unresolved_reverts: (map(select(.unresolved)) | length)
};
def candidate($id; $summary; $evidence; $confidence; $metrics): {
  id: "delivery-throughput:\($id)",
  dimension: "delivery-throughput",
  summary: $summary,
  locations: [{path: "."}],
  evidence: $evidence,
  rung: 2,
  confidence: $confidence,
  metrics: $metrics,
  size_hint: "M",
  human_gated: true
};
def revert_form: test("^Revert \"") or test("^revert(\\([^)]*\\))?!?: ");
def strip_own_ref: sub(" *\\(#[0-9]+\\)$"; "");

($raw | records | map({sha: .[0], at: (.[1] | tonumber? // null), ct: (.[2] | tonumber), subject: (.[3] // "")})) as $all
| ($bodies | records | map(select((.[1] | tonumber) >= $since))
   | reduce .[] as $b ({}; .[$b[0]] = ($b[2] // ""))) as $body_by_sha
| ($all | map(select(.ct >= $since))) as $scope
| (reduce ($all[] | {n: (.subject | capture("\\(#(?<n>[0-9]+)\\)$").n), sha, ct}) as $p ({}; .[$p.n] = $p)) as $by_pr
| ($members | records | map({deploy: .[0], sha: .[1], at: (.[2] | tonumber? // null), text: (.[3] // "")})) as $mem
| (reduce $all[] as $d ({}; .[$d.sha] = $d.sha)
   | reduce $mem[] as $m (.; .[$m.sha] //= $m.deploy)) as $owner
| (reduce $mem[] as $m ({}; .[$m.deploy] += [$m.at])) as $member_at
| (reduce $mem[] as $m ({}; .[$m.deploy] += [$m.text | split("\n")[0] // ""])) as $member_subjects
| (reduce ($reachable | split("\n")[] | select(length > 0) | split("\t")) as [$deploy, $named] ({}; .[$deploy] += [$named])) as $reach
| def candidate_subjects($s):
    [$s
      | (capture("^Revert \"(?<s>.*)\"").s,
         (select(test("^revert(\\([^)]*\\))?!?: "))
          | sub("^revert(\\([^)]*\\))?!?: *"; "")
          | (capture("\"(?<s>.*)\"").s, ., strip_own_ref)))];
  (reduce (
     ($scope[] | select(.subject | revert_form) | candidate_subjects(.subject)[]),
     ($member_subjects[]?[]? | select(revert_form) | candidate_subjects(.)[])
   ) as $k ({}; .[$k] = true)) as $wanted_subjects
| (if ($wanted_subjects | length) == 0 then {}
   else reduce $all[] as $d ({};
     (if $wanted_subjects[$d.subject] then .[$d.subject] += [{sha: $d.sha, ct: $d.ct}] else . end)
     | ($d.subject | strip_own_ref) as $s
     | if $s != $d.subject and $wanted_subjects[$s] then .[$s] += [{sha: $d.sha, ct: $d.ct}] else . end)
   end) as $by_subject
| ($scope | map(. as $r
    | ($body_by_sha[$r.sha] // "") as $body
    | def subject_target($s):
        ($by_subject[$s] // [])
        | map(select(.ct <= $r.ct and .sha != $r.sha))
        | max_by(.ct) | .sha | select(. != null);
    def subject_targets($s): [candidate_subjects($s)[] | subject_target(.)] | unique;
    ($reach[$r.sha] // [] | map(select(($owner[.] // "") != $r.sha))) as $named
    | ($named | map($owner[.] // empty) | unique) as $by_sha
    | (.subject | revert_form) as $own_revert
    | (if $own_revert and ($by_sha | length) == 0 then
         [($body | scan("(?i)(?:^|[^A-Za-z0-9_])reverts[ \t]+(?:[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)?#([0-9]+)") | .[0]),
          (.subject | strip_own_ref | scan("\\(#([0-9]+)") | .[0])]
         | unique | map($by_pr[.] // empty | select(.ct <= $r.ct and .sha != $r.sha) | .sha) | unique
       else [] end) as $pr_targets
    | ([($member_subjects[$r.sha] // [])[] | select(revert_form) | subject_targets(.)[]] | unique) as $member_targets
    | (if ($by_sha | length) > 0 then $by_sha
       elif $own_revert and ($pr_targets | length) > 0 then $pr_targets
       elif $own_revert then subject_targets(.subject)
       else $member_targets
       end) as $targets
    | . + {targets: $targets,
           rework: (($named | length) > 0 or $own_revert or ($member_targets | length) > 0),
           unresolved: ($own_revert and ($targets | length) == 0)})) as $graded
| (reduce $graded[] as $r ({};
     reduce $r.targets[] as $t (.; .[$t] += [$r.ct]))) as $revert_cts
| ($graded | map(select(.ct < $until)) | map(. as $d
    | ([$revert_cts[$d.sha][]? | select(. >= $d.ct)] | min) as $fixed_at
    | (($member_at[$d.sha] // []) | length == 0) as $no_members
    | {ct,
       rework,
       unresolved,
       same_ts: ($d.at == $d.ct and $no_members),
       lead: ([(([$d.at] + ($member_at[$d.sha] // [])) | map(numbers) | min // $d.ct) as $start | $d.ct - $start, 0] | max),
       failed: ($fixed_at != null),
       recovery: (if $fixed_at == null then null else $fixed_at - $d.ct end),
       period: (.ct | period)})) as $reported
| (reduce $reported[] as $d ({}; .[$d.period] += [$d])) as $by_period
| (($until - $since) / 86400) as $days
| ($reported | stats + {deployments_per_week: ((length * 7 / $days * 100 | round) / 100)}) as $totals
| (reduce range($since; $until; 86400) as $day ({};
     ([($day + 86400), $until] | min) as $end
     | .[$day | period] += (($end - $day) / 86400))) as $period_days
| ([range($since; $until; 86400) | period] | unique
   | map(. as $p | {period: $p} + (($by_period[$p] // []) | stats))) as $trend
| (if $totals.squash_same_timestamp_share != null and $totals.squash_same_timestamp_share >= 0.5
   then "squash landings share author and committer timestamps (at == ct); git change lead time reads low, use --pr-cycle-time for PR open-to-merged cycle time"
   else null end) as $caveat
| if $handoff == 0 then
    {
      deploy_signal: $signal,
      branch: $branch,
      bucket: $bucket,
      since: ($since | todate | .[0:10]),
      until: ($until - 1 | todate | .[0:10]),
      lead_time_caveat: $caveat,
      totals: $totals,
      trend: $trend
    }
  else
    ([
      (if $shallow == "true" then {
         code: "history-shallow",
         surface: "git history",
         detail: "repository clone is shallow; delivery metrics and revert resolution may miss earlier history"
       } else empty end),
      (if $caveat != null then {
         code: "squash-timestamps-collapsed",
         surface: "git author/committer timestamps",
         detail: "\(pct($totals.squash_same_timestamp_share)) of deployments have identical author and committer timestamps (at == ct); git change lead time reads low; run --pr-cycle-time for PR open-to-merged cycle time"
       } else empty end)
    ]) as $gaps
    | ($trend | map(select(.deployments > 0))) as $active
    | (if ($trend | length) >= 2 and $totals.deployments >= 4 then
         (($trend | length) / 2 | floor) as $cal_half
         | $trend[0:$cal_half] as $cal_early
         | $trend[($trend | length) - $cal_half:] as $cal_recent
         | ($cal_early | map(.deployments) | add // 0) as $ce_dep
         | ($cal_recent | map(.deployments) | add // 0) as $cr_dep
         | ($cal_early | map($period_days[.period] // 0) | add // 0) as $ce_days
         | ($cal_recent | map($period_days[.period] // 0) | add // 0) as $cr_days
         | (if $bucket == "week" then 7 else 30 end) as $unit_days
         | (if $ce_days > 0 then (($ce_dep / $ce_days * $unit_days) * 100 | round) / 100 else 0 end) as $e_freq
         | (if $cr_days > 0 then (($cr_dep / $cr_days * $unit_days) * 100 | round) / 100 else 0 end) as $r_freq
         | (if ($active | length) >= 2 then
              (($active | length) / 2 | floor) as $half
              | $active[0:$half] as $early
              | $active[($active | length) - $half:] as $recent
              | ($early | map(.deployments) | add) as $e_dep
              | ($recent | map(.deployments) | add) as $r_dep
              | {
                  e_cfr: ratio($early | map(.failed_deployments) | add; $e_dep),
                  r_cfr: ratio($recent | map(.failed_deployments) | add; $r_dep),
                  e_rr: ratio($early | map(.rework_deployments) | add; $e_dep),
                  r_rr: ratio($recent | map(.rework_deployments) | add; $r_dep),
                  e_lead: ($early | map(select(.change_lead_time_hours_median != null) | .change_lead_time_hours_median) | median),
                  r_lead: ($recent | map(select(.change_lead_time_hours_median != null) | .change_lead_time_hours_median) | median)
                }
            else
              {}
            end) as {$e_cfr, $r_cfr, $e_rr, $r_rr, $e_lead, $r_lead}
         | (if $shallow == "true" then "medium-low" else "medium-high" end) as $base_conf
         | [
             (if ($totals.squash_same_timestamp_share // 0) < 0.5
                 and $e_lead != null and $r_lead != null
                 and ($r_lead - $e_lead) >= 1
                 and (($e_lead == 0 and $r_lead >= 2) or ($e_lead > 0 and $r_lead >= $e_lead * 1.25))
              then candidate(
                "change-lead-time";
                "Git change lead time increased from \($e_lead)h to \($r_lead)h across \($bucket) periods";
                "Median git lead time rose from \($e_lead)h (early half) to \($r_lead)h (recent half) over \($totals.deployments) deployments; counter-metrics: change fail rate \(pct($totals.change_fail_rate)) (\($totals.failed_deployments) failed), rework rate \(pct($totals.deployment_rework_rate)) (\($totals.rework_deployments) rework, \($totals.unresolved_reverts) unresolved reverts)";
                $base_conf;
                {
                  early_median_hours: $e_lead,
                  recent_median_hours: $r_lead,
                  window_median_hours: $totals.change_lead_time_hours_median,
                  deployments: $totals.deployments,
                  change_fail_rate: $totals.change_fail_rate,
                  failed_deployments: $totals.failed_deployments,
                  deployment_rework_rate: $totals.deployment_rework_rate,
                  rework_deployments: $totals.rework_deployments,
                  unresolved_reverts: $totals.unresolved_reverts
                }
              ) else empty end),
             (if ($totals.failed_deployments >= 2 and $e_cfr != null and $r_cfr != null and ($r_cfr - $e_cfr) >= 0.05)
                 or ($totals.failed_deployments >= 3 and ($totals.change_fail_rate // 0) >= 0.15)
              then candidate(
                "change-fail-rate";
                "Change fail rate is elevated or rising (\(pct($totals.change_fail_rate)) over window)";
                "Change fail rate moved from \(pct($e_cfr)) (early half) to \(pct($r_cfr)) (recent half), totaling \($totals.failed_deployments)/\($totals.deployments) failed deployments; counter-metrics: \($totals.deployments_per_week) deployments/week, rework rate \(pct($totals.deployment_rework_rate)), unresolved reverts \($totals.unresolved_reverts)";
                (if $shallow == "true" or $totals.unresolved_reverts > 0 then "medium-low" else "medium-high" end);
                {
                  early_change_fail_rate: $e_cfr,
                  recent_change_fail_rate: $r_cfr,
                  change_fail_rate: $totals.change_fail_rate,
                  failed_deployments: $totals.failed_deployments,
                  deployments: $totals.deployments,
                  deployments_per_week: $totals.deployments_per_week,
                  deployment_rework_rate: $totals.deployment_rework_rate,
                  rework_deployments: $totals.rework_deployments,
                  unresolved_reverts: $totals.unresolved_reverts
                }
              ) else empty end),
             (if ($totals.rework_deployments >= 2 and $e_rr != null and $r_rr != null and ($r_rr - $e_rr) >= 0.05)
                 or ($totals.rework_deployments >= 3 and ($totals.deployment_rework_rate // 0) >= 0.15)
              then candidate(
                "rework-rate";
                "Deployment rework rate is elevated or rising (\(pct($totals.deployment_rework_rate)) over window)";
                "Rework rate moved from \(pct($e_rr)) (early half) to \(pct($r_rr)) (recent half), totaling \($totals.rework_deployments)/\($totals.deployments) rework deployments; counter-metrics: change fail rate \(pct($totals.change_fail_rate)) (\($totals.failed_deployments) failed), unresolved reverts \($totals.unresolved_reverts), \($totals.deployments_per_week) deployments/week";
                $base_conf;
                {
                  early_rework_rate: $e_rr,
                  recent_rework_rate: $r_rr,
                  deployment_rework_rate: $totals.deployment_rework_rate,
                  rework_deployments: $totals.rework_deployments,
                  deployments: $totals.deployments,
                  deployments_per_week: $totals.deployments_per_week,
                  change_fail_rate: $totals.change_fail_rate,
                  failed_deployments: $totals.failed_deployments,
                  unresolved_reverts: $totals.unresolved_reverts
                }
              ) else empty end),
             (if $e_freq >= 2 and $r_freq <= $e_freq * 0.7
              then candidate(
                "deployment-frequency";
                "Deployment frequency dropped from \($e_freq) to \($r_freq) per \($bucket)";
                "Average deployments per \($bucket) fell from \($e_freq) (early half) to \($r_freq) (recent half); counter-metrics: change fail rate \(pct($totals.change_fail_rate)) (\($totals.failed_deployments) failed), rework rate \(pct($totals.deployment_rework_rate)) (\($totals.rework_deployments) rework)";
                $base_conf;
                {
                  early_deployments_per_period: $e_freq,
                  recent_deployments_per_period: $r_freq,
                  deployments_per_week: $totals.deployments_per_week,
                  deployments: $totals.deployments,
                  change_fail_rate: $totals.change_fail_rate,
                  failed_deployments: $totals.failed_deployments,
                  deployment_rework_rate: $totals.deployment_rework_rate,
                  rework_deployments: $totals.rework_deployments
                }
              ) else empty end)
           ]
       else [] end) as $candidates
    | {
        schema_version: "candidate-handoff/v1",
        producer: {
          plugin: "work-items",
          skill: "measure-delivery",
          script: "skills/measure-delivery/scripts/delivery-metrics.sh"
        },
        repo: $repo_id,
        status: (if ($gaps | length) == 0 then "ok" else "partial" end),
        elapsed_ms: $elapsed_ms,
        candidates: $candidates,
        gaps: $gaps
      }
  end
