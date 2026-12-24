# Diff Risk

How `scripts/diff_risk.py` rates a change on the unattended merge path, and which changes hold for a
person. `score(RiskInput) -> RiskResult` reads nothing itself: the caller hands in the pull request,
the config at the base SHA and the review-lane evidence. When the unattended gate applies the score
is in [safety-unattended.md](safety-unattended.md).

A LOW score merges. So does a MED score whose every reason is a size, a reported review finding, a
`cost-finding` or a `no-patch:<path>` (`holds`); every other reason holds. Missing or
unrecognized data rates a holding reason, and input that cannot be read at all rates HIGH as
`high-path:**`. A size limit that cannot be read, or a missing line limit in the local babysit lane,
rates `limit-unreadable`. No lane clears it: it holds until a separate pull request makes the setting
its text names a count on the default branch.

## Path floor

`FLOOR_CLASSES` is the HIGH path floor that every repository shares. `merge.diff-check.floor-paths`
rows add to it and cannot drop or loosen a built-in row, and `merge.diff-check.denied-paths` join it.

- `trust` and `gate` rows rate HIGH as `high-path:<glob>`. The built-in `trust` rows are code owners,
  submodules, `docs/conventions/pr-pipeline.yaml`, and this skill's scorer and merge engine. The
  built-in `gate` rows are agent instructions and agent settings, such as `**/AGENTS.md` and
  `**/.claude/**`.
- `enforcement` rows rate HIGH as `review-path:<glob>` instead, which a clean security review bound
  to the head clears (`security_review_clean`). So does a path in `RiskInput.author_reviewed` that
  matches a `gate` row of `floor-paths`, unless the row sets `author-lift: false` or names a
  workflow. No built-in row allows that.
- `**` spans any number of segments and `*` stays within one. A glob also covers everything under it,
  so `plugins/foo` matches `plugins/foo/x.md`, and `X/**` matches `X` itself.
- Globs match case-insensitively, because a file system that ignores case reads `Codeowners` as
  `CODEOWNERS`.
- A path is safe only when each segment is non-empty, uses only `[A-Za-z0-9._-]` and does not end in
  `.`, which Windows drops. Any other path could alias another one, so it rates HIGH as `high-path:**`. So does a rename
  or copy with no previous path, a change with no previous mode, and a symlink, a submodule or a
  change of file type.

## Manifest changes

With `merge.diff-check.high-path-floor` on, a plugin or marketplace manifest is compared base against
head and rates HIGH as `manifest-review-required` when it installs or runs something new:

- in `plugin.json`, a changed `_EXECUTABLE_KEYS` value or `experimental.monitors`;
- in `marketplace.json`, a plugin entry added, removed or renamed, a changed entry `source`, or a
  changed marketplace `name`;
- a manifest that is removed, renamed, copied, unreadable or repeats a key.

With the switch off the reason goes to `RiskResult.skipped`.

## Trusted actors

A change to `TRUSTED_ACTORS_PATH` rates HIGH as `trust-gate:trusted-actors` in every lane, whatever
the floor switches say. Only a change that does nothing but remove entries passes.

## Charges

Only a change that can start a real new charge rates HIGH as `cost-review-required`, in every lane.
Model usage under a subscription or prepaid credit is not one; neither are hosted minutes and
artifact storage on a public repository.

- Billed infrastructure: a `COST_PATHS` file, a file under a `RiskInput.pulumi_dirs` directory, or
  every file when those directories could not be listed.
- A workflow or pipeline file with no patch, or one renamed or copied in from another place.
- Outside a public repository, a workflow that adds a `runs-on:`, `windows`, `macos` or `cron` line,
  raises `retention-days`, or raises a timeout. A timeout counts on a workflow that names a model leg,
  calls a local workflow or action, or cannot be read. A `leg-timeout-minutes` where none was is a
  cap, not a raise.
- A runner value the change gains: on a public repository only one that `_FREE_RUNNER` does not
  match and that has no `self-hosted` label, elsewhere any. Matrix values, input defaults and the inputs of a called workflow count.

Only `RiskInput.cost_decision`, an owner decision that the caller verified, clears it. A
`pr-pipeline.yaml` change off `_SAFE_PIPELINE_LINE` is the MED `cost-finding`, which does not hold.

## Credentials, agents and write tokens

Only a person clears these four; a cost decision does not. A moved or repinned line is not new: gains are
counted against the lines the patch removes.

| Reason | The change gains |
|---|---|
| `secret-exposure-review` | a secrets reference, in the patch or in the head text against the base text |
| `agent-surface-review` | a `_MODEL_ACTIONS` step or a `_MODEL_PACKAGE` run, or a composite action file with no patch |
| `permission-widening-review` | a write scope for a job. A job left with no `permissions:` of its own or at the top level counts, and so does text that cannot be read, a repeated key or an alias |
| `privileged-trigger-review` | a `PRIVILEGED_TRIGGERS` trigger |

Where PyYAML is not installed, the last two are judged from the text alone.

## Findings and unread files

- Only a CRITICAL security finding holds (`security-finding`). Every other open finding is the MED
  `findings:<lane>`, which does not hold.
- A file that the files API sends no patch for holds as `unreviewed-patch:<path>`. It is the MED
  `no-patch:<path>`, which does not hold, when it is media (`MEDIA_SUFFIXES`), when its blob ids show no unread
  content, or when a review read the change (`ChangedFile.diff_read`).
- A listing past the files API's cap can never be read whole, so it holds as `files-capped`.
- Malformed data takes the nearest code: `files-incomplete` for a file or the listing,
  `limit-unreadable` for a size limit, `high-path:**` for the configured path set or a file mode.
