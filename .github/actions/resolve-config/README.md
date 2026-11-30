# resolve-config

Read a repository's PR pipeline config from the base-SHA checkout, validate it, and resolve one
lane and activity into what the runner needs: the skill or script, the models profile (model,
effort, turn budget) and the App token grant. The config's contract is the
[`pr-pipeline` convention](../../../docs/conventions/pr-pipeline/README.md).

## Inputs

| Input | Default | Meaning |
|---|---|---|
| `lane` | empty | The lane, its workflow's file stem; required unless `model-route` is set |
| `activity` | empty | The activity to select from the lane's slots |
| `model-route` | empty | A run that is no lane activity (`verify-pr`, `review-code`, `review-security`, `triage-issue`, `summarize-reuse`, `adjudicate-feedback`, and `resolve-issue` for the upkeep and release intake model jobs): resolve only its models profile. Set it or `lane`, not both |
| `base-path` | `.base` | The base-SHA checkout; every config, schema and vocabulary read is under it |
| `standards-path` | empty | A standards checkout (`download-standards`' `path`), made before head code ran; when set, the vocabulary and trusted-actor list are read from under it instead |
| `config-path` | `docs/conventions/pr-pipeline.yaml` | The config, relative to `base-path`; for test callers only |
| `output-path` | required | Where the `ResolvedConfig` JSON file is written |
| `event-name`, `event-path` | the run's event | Decide an `events` predicate |
| `pr-number` | empty | `check-trusted-trigger`'s `pr-number` output |
| `head-sha` | empty | The gated head SHA; a `mergeable` predicate needs it |
| `prepare-supported` | `false` | `true` only from a runner that performs a leaf's `prepare` step |
| `applied-by-supported` | empty | The `applied-by` keys this runner hands on, comma- or space-separated; `pr-run-activity-read.yml` passes `patch` |
| `github-token` | `${{ github.token }}` | Read-only; used only when a predicate needs the PR's labels, draft state, mergeability or changed files |

It reads the config and `docs/conventions/pr-pipeline/pr-pipeline.schema.json` under `base-path`,
and the vocabulary and the trusted-actor list from `components/github-actions-conventions/` and
`components/trusted-actors/` under `standards-path`; a path that resolves outside its checkout is
an error. Without `standards-path` the vocabulary is missing, so it rejects the config. The lane rules
([`lane-rules.json`](lane-rules.json)), per-leaf rules ([`activity-rules.json`](activity-rules.json))
effect grants ([`effect-grants.json`](effect-grants.json)) and patch rules
([`patch-rules.json`](patch-rules.json), validated by
[`patch-rules.schema.json`](patch-rules.schema.json)) ship in this folder, which a lane runs from its
own base checkout.

## Central lane grants

[`lane-grants.json`](lane-grants.json) holds one row per repository the lanes token broker admits,
keyed by repository id ([ADR 0085](../../../docs/adr/0085-run-org-lanes-from-ci-workflows-under-one-lanes-app-with-central-grants.md)
Decision 2): `repository` (a label for readers; the id is the key), `lanes` (each lane the
repository may run, mapping each activity to its effect, which `effect-grants.json` turns into
permissions) and `trusted-actors` (actors trusted in that repository beyond the trusted-actor
list, in its `actors` entry shape). A repository with no row, or a lane or activity missing from its row, gets no
token. Today's rows reproduce what each repository's own configuration grants; this action does
not read the file, and the broker reads it only after its one-time change (ADR 0085 Decision 7).
No lane patch can change it or the trusted-actor list: every [patch rules](patch-rules.json) row
refuses both (`lane-grants`).

## What it rejects

The step fails and writes no file when:

1. The config is missing, is not valid YAML (duplicate keys and aliases included), or fails the
   schema.
2. It sets `extends:`, with any value.
3. A leaf's `effect` or `gating` is one its lane's `lane-rules.json` row forbids, for every leaf
   of every composite in the lane (`forbidden-by-lane`); or a leaf's `effect` is one its own
   `activity-rules.json` row forbids, in any lane or none (`forbidden-by-activity`). A leaf with no
   row in `activity-rules.json` is valid; a missing or malformed file, or a forbidden effect `effect-grants.json` lacks, is rejected
   (`activity-rules`).
4. A lane's `stage` differs from its `lane-rules.json` row, or the lane has no row; or the row's
   `activity-grants` maps an activity to anything but exactly `{ "actions": "read" }`
   (`lane-grant`). A name the lane does not hold adds nothing.
5. A lane slot's `needs:` names an activity that is not one of the lane's slots
   (`needs-outside-lane`), or a composite child's names one that is not its sibling
   (`needs-not-sibling`).
6. A lane or activity name, composite names included, fails the vocabulary, or the vocabulary is
   missing.
7. A slot or composite child names an undefined activity, a leaf appears more than once in a lane's
   expanded tree, or the requested lane or activity is absent; a composite key is never a
   requested activity (`undefined-activity`).
8. `config-path` is absolute, contains `..`, has a basename other than `pr-pipeline.yaml`, or sits
   under `.github/actions/`; or the file it names resolves outside `base-path`.
9. An activity is named `run` or `report`, the runner's own job names.
10. A composite contains itself, directly or through another (`activity-cycle`), or holds a
    composite, which would put a leaf more than two layers below its lane (`activity-depth`).
11. A leaf sets `prepare` with an effect its mode does not take: `ci-context` needs `read`,
    `apply-patch` `mutate-branch`; the others need `applied-by.patch` (`invalid-prepare`).
12. The selected leaf applies and sets `prepare`, and `prepare-supported` is not `true`: the
    runner would run the skill without its prepare step. The action checks this; `resolveGrant`
    does not.
13. An `applied-by` target is not a script activity, a `patch` target does not set
    `prepare: apply-patch`, or a lane that holds the producer lacks the target or its slot does not
    `needs` the producer (`invalid-applied-by`).
14. The patch rules or their schema are missing, fail the schema, or a row does not refuse the
    universal set, commits with the base as a parent with an `allow` other than exactly
    `[merge-result]`, or a patch-producing activity's prepare mode has no row (`patch-rules`). The
    action checks this right after `loadConfig` (rejections 1-11, 13, 16 and 17) and before it gathers
    any fact or resolves a slot, for every lane; rejections 12 and 15 come after the slot
    resolves. `loadConfig` and `resolveGrant` do not check the patch rules, so the token broker
    never reads these files.
15. The selected leaf applies and its `applied-by` sets a key `applied-by-supported` does not name
    (`applied-by-unsupported`). The action checks this; `resolveGrant` does not.
16. `models.default-profile` or a route names a profile `models.profiles` does not define
    (`undefined-profile`), or a route key is neither a skill activity nor a run route
    (`verify-pr`, `review-code`, `review-security`, `triage-issue`, `summarize-reuse`, `adjudicate-feedback`; `undefined-route`), so a mistyped route cannot quietly take the default.
17. A skill leaf's `effect` is not `read` (`skill-not-read`), in any lane or none: a skill runs
    only in the read runner, which holds no write token, and a script activity applies or publishes
    what it hands on. The schema refuses it first; the reader repeats the check so it holds whatever
    schema it is given.

It also fails when a predicate it decides cannot be decided: `pulls/{n}/files` lists 3000 files or
fewer than the PR's `changed_files`, a predicate needs the PR and there is no `pr-number`, or a
`mergeable` predicate has no `head-sha`. With `activity` set it decides only the selected slot's
predicates, so another slot's predicate cannot fail the run; without it, every enabled slot's.

`mergeable` comes only from `GET /pulls/{n}`, never from the event payload, and only from a
response whose `head.sha` is `head-sha`: `mergeable: false` is `conflicting`, `true` is `clean`.
While the answer is null or describes another head, it reads again, three reads 5 seconds apart at
most, then leaves the fact unknown, which skips the slot with `prerequisite-missing`. `draft` comes
from the `pull_request` payload or the same response; on `workflow_dispatch`, labels, draft state
and mergeability all come from one response when its first read settles. A `labels-absent`
predicate always reads labels from that response, never from the payload, so a hold added after
the event still holds a queued run.

On an `issues` event there is no PR: `labeled` and `field_added` map to the events of the same name,
labels come from the issue in the payload (a `labels-absent` predicate reads `GET /issues/{n}`
instead), and with `models.issue-status` set the trusted Work status is folded into them as
`read-status.mjs` `statusLabels` does, so a field-only `agent-ready` matches `labels: [agent-ready]`.

## Output

The file at `output-path` holds `version`, `source` (`base-path`, `config-path`), `lane` (name,
stage, enabled, and every slot resolved), `selected` (the requested activity's slot, or null),
`loop`, `review-threads`, `limits` and `merge`. A slot whose activity sets `applied-by` carries it. Every default is applied: `scope` `diff`, `enabled` true, `loop` 2 and 3,
`review-threads.reviewer-ids` `[]` (`review-threads.lane-cleared` passes through only when set),
the `limits` ([README, Limits](../../../docs/conventions/pr-pipeline/README.md#limits)),
`merge.rung` `off`, `stack-landing` `manual`. A skill slot carries `models`: its profile name and
that profile's `model`, `effort` (null when unset), `subagent-model` (`inherit` when unset) and
`max-turns`, from its activity's route, else `models.default-profile`, else, with no `models`
block, the built-in `standard` profile (model `opus`, 75 turns); a model outside `haiku`,
`sonnet` and `opus` resolves to `opus`. That excludes `fable` and `best` on purpose (`best` names
Fable on Claude Code before v2.1.321): the lanes run no frontier model until
the owner sets a Fable allowance for them, and the schema refuses both on a profile (`pr-pipeline.schema.json`, `model` and `subagent-model`), so
this rule catches a config that reached the resolver unchecked. The upstream alias list is
[model-config, Model aliases](https://code.claude.com/docs/en/model-config#model-aliases), as of
2026-11-09; recheck when an alias is added or retired. At input `model-rung` 1 the
profile's `escalate-to` replaces that profile, one rung at most; a script slot carries `models`
null. A skill slot with input `issue`, in a config with `models.issue-dimensions`, unless its
`applied-by` names `triage-verdict` (the triage that sets those dimensions), also carries
`issue-dimensions` and `timeout-minutes`, and its `max-turns` is the dimensions' turn cap; its
Complexity's `complexity-profiles` entry, when there is one, replaces the route's profile. The
issue's field values are read over REST (`issue-field-values`, which needs `issues: read`) and
their setters from the GraphQL field events, unless input `issue-dimensions` names what an
earlier resolve read. A value counts only when its latest setter is a listed human on the base
trusted-actor list or the lanes App, and a field with no counted value reads as small, medium or
known; an option no entry maps fails the step (`unmapped-dimension`); an applying slot becomes
`research-first`, `probe-first` or `split-required` in that order
([README, Models](../../../docs/conventions/pr-pipeline/README.md#models)). `dimensions.mjs`
reads them; beside it, `issue-status.mjs` collapses an issue's labels to its
`models.issue-status` state and reads its Work status field under the same setter rule plus
the bot setters (`statusBotSetters`: the listed `bot-setters` entries when the config sets them,
else github-actions[bot] and the trusted list's `melodic-` bots but the lanes App) for every state
but agent-ready, failing on an option no entry maps
(`unmapped-status`); a slot's `labels` and `labels-absent` predicates read it on an `issues` event, as above. `resolve-config.mjs`'s `fieldEvents` reads an issue's
field events with actor, time and values, and `fieldSetters` folds them to each field's latest
setter. `write-status.mjs` holds the state writer (`statusWriter`, whose `set` and
`leaveAgentReady` throw `StatusWriteError`). `read-status.mjs` hands the
status-label readers outside resolve (the WIP cap, born-triaged, intake re-entry, the triage
sweep, work-unblock) the issue's labels as that field decides them: every mapped status label,
holds and agent-ready included, is dropped, and a trusted field state adds its own first label.
An unset field adds none, and an unset `models.issue-status` leaves the labels as they are; a
failed read, a read past the reader's limit, or a config that cannot be loaded throws
`StatusReadError`. Its `statusEvents` adds the field's changes to the REST events as label events
and drops the REST events of mapped status labels from `field-events-since` on, and
`resolve-config.mjs`'s `issuesByStatus` lists open issues by trusted field state, an unset field
listing as `needs-triage`, the floor; an issue whose field value and newest event still disagree is left out,
named in the result's `held` and a `::notice::`. A slot's `applies-when` replaces its activity's. `merge.diff-check.denied-paths` resolves
to the config's own list, with nothing added.

The lane's slots are its leaves: each composite is replaced by its children, depth first in list
order. A leaf is enabled only when the lane, every slot on its path and its own slot are; it must
pass every composite predicate on its path and its own, and a composite's `paths` also narrows the
leaf's `changed-paths`. Its `needs` are the needs of each slot on its path, then its own, with a
composite named in `needs` replaced by its leaves. Its `applies-when` is its own predicate, and a
leaf that sets `prepare` carries it.

Each resolved slot carries `applies` and `skip-reason`: `disabled-by-config` when the lane or a
slot on the path sets `enabled: false`, `not-applicable-paths` when a `paths` predicate misses,
`awaiting-human` when a `labels-absent` label is on the PR, `not-applicable` when a `labels`,
`events`, `mergeable` or `draft` predicate misses, and `prerequisite-missing` when
mergeability stayed unknown, in that order when several miss. An enabled slot whose predicate was
not decided carries `applies` and `skip-reason` null. Its `grant` is the effect's row in
`effect-grants.json`, plus `actions: read` when its lane's `lane-rules.json` row lists the leaf
under `activity-grants`. The step fails when that row does not set exactly `contents`,
`pull-requests` and `issues`, each `read` or `write`, or when an `effect` is not a string: an empty
grant would mint a token with every App permission.

A slot whose activity declares the `changed-paths` input and applies also carries
`changed-paths`: the PR's changed files the head still holds, filtered as the
[skill activities contract](../../../docs/conventions/pr-pipeline/pr-run-activity.md#skill-activities)
states. It selects what the activity is asked to work on and is not a control; for a write effect,
or a skill whose `applied-by` sets `patch`, it leaves out instruction surfaces and every path in
the base `.github/CODEOWNERS`. An empty
result turns the slot into `not-applicable-paths`. Declaring the
input makes the reader fetch the PR's files even without a `paths` predicate.

Step outputs: `enabled` and `slots` (a JSON list of names); with `activity`, also `kind`,
`effect`, `gating` (`gate` or `advisory`), `skill`, `script`, `profile`, `claude-args`,
`settings-json`, `max-turns`, `model`, `effort`, `reads-untrusted`, `applies`, `skip-reason`, `contents`,
`pull-requests`, `issues`, `actions` (`read`, or empty when the grant has none) and `can-commit` (`false` only when `contents` is `read`), `prepare`
only when the leaf sets it, and `issue-dimensions` and `timeout-minutes` only when the slot reads
issue dimensions. `args` is free text and stays in the file.

`claude-args` is `--model <alias>`, then `--max-turns <n>`, then
`--effort <level>` when the profile sets one; `settings-json` is
`{"env":{"CLAUDE_CODE_SUBAGENT_MODEL":"<alias>"}}`, or empty for `inherit`, which upstream treats
the same as unset. The variable is a default a spawn's `model` or an agent's frontmatter outranks:
[sub-agents, Choose a model](https://code.claude.com/docs/en/sub-agents#choose-a-model), as of
2026-10-31; recheck when that section changes the variable's rank or its `inherit` value.
`claude-args` and `settings-json` are built only
from schema enums and an integer, and the step fails on any other `claude-args` shape. `model` and
`effort` are the same values for a caller on ci-workflows' `run-claude-cli`: `model` is the alias;
`effort` is empty when the profile sets none. A script gets all six model outputs empty.

With `model-route` the step resolves no lane: the file holds `version`, `source`, `route` and
`models`, and the step outputs are `profile`, `claude-args`, `settings-json`, `max-turns`, `model`
and `effort` for that route.

## Token broker entry point

`resolve.mjs` exports `resolveGrant(files, { lane, activity, configPath })` for the token broker,
which fetches `effect-grants.json` and `lane-rules.json` from this repository's default-branch tip
and decides a lane's App token grant through it. It runs the same file checks as the action
(rejections 1-11, 13 and 16 above) and the effect-grant check, for one required leaf `activity`, and returns
`{ effect, grant }`, where `grant` is a frozen copy of the effect's row in `effect-grants.json` with
the activity's `activity-grants` entry added. A
slot whose lane or slot sets `enabled: false` gets no grant: it rejects with `slot-disabled`. It
decides no `applies-when` predicate, so it takes no facts. `applies-when` is not an authorization
control: it decides whether a slot runs, never what its token may do. Like `resolve()`, it throws
a `Rejection` whose `code` names the failure. `files.activityRules` is required: a caller that
passes none is rejected with `activity-rules`. The broker passes only the files its
`binding.mjs` reads (`TRUST_FILES` from the caller's main, the vocabulary and trusted-actors list
from standards main), so a file `loadConfig` comes to need must join that list, and the files
azure-iac's `src/lanes-token-broker/test/helpers.mjs` serves, in an azure-iac change deployed
before this one merges. The broker loads `resolve.mjs` and the sibling modules it imports
from this repository's `main`, whichever repository calls, beside its own `ajv` and `yaml`;
[`broker-vendoring.test.mjs`](broker-vendoring.test.mjs) checks the lists, the import walk and the
packages against a copy of the broker's.

## Job contract

A job that uses this action:

- Runs it after [`check-kill-switch`](../check-kill-switch/README.md) and
  [`check-trusted-trigger`](../check-trusted-trigger/README.md) both proceed, and before the PR
  head is checked out, from the base checkout: `uses: ./.base/.github/actions/resolve-config`.
- Leaves it without `continue-on-error`. An invalid config fails red; it is never a skip and never
  `proceed=false`.
- Passes `config-path` only from a test caller, never from a production dispatch input.
- Passes `standards-path` only from a `download-standards` step that ran before any head code:
  head code shares `$RUNNER_TEMP`, where that checkout sits.
- Reads `args` from the file at `output-path`, never from a step output.

## Tests

`npm ci && npm test` in this directory runs `node --test`, with no network. Unit tests use the
minimal vocabulary in `fixtures/vocabulary.json` and the live schema; one integration test reads
the synced standards vocabulary and is skipped, with a message, while that file is absent. CI runs
the suite in the `Test resolve-config` step of the `test-node` job of
`.github/workflows/pr-require-checks.yml`.
