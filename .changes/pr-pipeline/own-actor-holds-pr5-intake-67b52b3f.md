---
bump: patch
---

### Changed

- Intake admission no longer holds work for a person on rules that guard only against our own actors. admission-rules.json `own-actor-holds` names each one, off unless set true (read by admit.mjs `ownActorHolds` through merge-holds.mjs `switchOn`), and admission logs each hold a switch skipped: `own-agent-edit` (an own-agent filing a listed human or another own agent edited; an outsider's or github-actions[bot]'s edit still holds), `own-agent-source` and `own-agent-size` (an own-agent filing's source-label and size holds), `parent-filer` (a parent an own agent filed now counts), `agent-decision-record` (agent answers count without the App's record comment), `attended-remover` (any removal of `attended` counts), and in apply-verdict `earlier-intent-carry` (an earlier verdict's intent flag no longer carries) and `needs-human-workflow` (needs-human the lanes App set for workflow reasons only is released on a clean verdict; only a marker on the first line of a lanes App comment counts). Untrusted provenance, outside-actor, security, cost and intent holds are unchanged.
- needs-human carries a reason marker, `<!-- needs-human lane=<lane> reason=<security|cost|intent|design|workflow> -->` (lib/stop-reason.mjs `holdReasonMarker`, read by `workflowOnlyHold`). post-triage's escalation note marks a credential, an unread denial count or a model comment that carries such a marker (which now escalates) `security`, and the model's ask `intent`; an unmarked needs-human still holds.
