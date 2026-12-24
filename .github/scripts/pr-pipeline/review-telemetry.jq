def review_stage_completed:
  .schemaVersion == 1
  and .eventType == "stage.completed"
  and .stage == "review"
  and .status == "completed"
  and (.repository // "") == $repo
  and (.workItemRef == null or ((.workItemRef.id // "") | tostring) == $pr);
def review_run_matches:
  ((.runRef.id // "") | tostring) == $run_id
  and ((.runRef.attempt // "") | tostring) == $attempt;
def review_dispatch_succeeded:
  .dispatchMetadata.capability == "pull-request-review"
  and .dispatchMetadata.outcome == "success"
  and .dispatchMetadata.entityKind == "pr"
  and ((.dispatchMetadata.entityId // "") | tostring) == $pr
  and ((.dispatchMetadata.runId // "") | tostring) == $run_id
  and ((.dispatchMetadata.runAttempt // "") | tostring) == $attempt;

if $answer == "recorded-base" then
  [ .[] | select(review_stage_completed and review_dispatch_succeeded and review_run_matches)
    | (.dispatchMetadata.baseRef // "") | tostring ]
  | if length == 0 or any(.[]; . == "") then ""
    else unique | if length == 1 then .[0] else "~several" end end
else
  (any(.[]; review_stage_completed and review_run_matches and review_dispatch_succeeded)
  and any(.[];
    (.resourceSpans[0].scopeSpans[0].spans[0].attributes // []) as $attrs
    | (($attrs[] | select(.key == "automation.stage") | .value.stringValue) == "review")
    and (($attrs[] | select(.key == "automation.capability") | .value.stringValue) == "pull-request-review")
    and (($attrs[] | select(.key == "automation.status") | .value.stringValue) == "pass")
    and (($attrs[] | select(.key == "cicd.pipeline.run.id") | .value.stringValue) == $run_id)
    and ([$attrs[] | select(.key == "automation.entity.kind") | .value.stringValue] as $ekinds
      | ($ekinds | length) == 0 or (($ekinds | length) == 1 and $ekinds[0] == "pr"))
    and ([$attrs[] | select(.key == "automation.entity.id") | .value.stringValue] as $eids
      | ($eids | length) == 0 or (($eids | length) == 1 and $eids[0] == $pr))
    and ([$attrs[] | select(.key == "automation.repository") | .value.stringValue] as $erepos
      | ($erepos | length) == 0 or (($erepos | length) == 1 and $erepos[0] == $repo))
    and ((.resourceSpans[0].scopeSpans[0].spans[0].status.code // 0) == 1)))
  | tostring
end
