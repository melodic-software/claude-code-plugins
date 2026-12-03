# The prototype lane

`work-prototype-issue` builds a throwaway prototype for an issue whose Work status is
`needs-prototype`, set by intake's verdict (`needs_prototype` in the triage verdict) or by a listed
human. Its gate job (`.github/scripts/work-prototype-issue/gate.mjs`) holds no model and no write
token: `check-trusted-trigger` (`require-kind: human`, with the lanes App admitted only for the
`needs-prototype` option through `app-field-option`) stops a run unless a listed human or intake set
the field and a listed human started any rerun, and `gate.mjs` stops it unless `models.issue-status`
maps a `needs-prototype` option, the field change set that option, the issue's author is a listed
human or the lanes App and it carries no `provenance: untrusted` or `security: outside-actor` hold
(`untrusted-author`, `untrusted-label`; admission also refuses an issue carrying either hold), and the issue's counted
Work status is `needs-prototype`. The
concurrency group queues one round per issue at a time. It writes a
context file of the issue, every listed human's comment so far and the current prototype, scans it
for credentials and hands it to `work-prototype-issue-build.yml`, whose three model legs run
sandboxed with no Bash (`model-tools.json`) and return the prototype's files as structured output,
sealed for the `Scan` job. `Push Prototype` writes them, on a lanes App token for the
`push-prototype-branch` slot (`mutate-branch`), to the issue's folder
`<key>-<slug>/prototype` on its dossier branch `<dossier_branch_prefix><number>-<slug>` (created
from main on first use, reused by number after), removing the files a round leaves out and never
force-pushing. `Post Comment`, on a token for `post-prototype-comment` (`publish-artifact`),
posts one comment linking the folder only after it reads the branch at the pushed commit with the
files under the folder. Nothing deploys a preview: the files are opened locally from the branch.
