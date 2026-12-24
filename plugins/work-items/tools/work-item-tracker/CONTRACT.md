# Work-item tracker seam contract

## Contents

- [Prerequisites](#prerequisites)
  - [Degradation without `gh` (cloud / MCP-only sessions)](#degradation-without-gh-cloud--mcp-only-sessions)
- [Setup (binding file)](#setup-binding-file)
- [Verbs (core public surface)](#verbs-core-public-surface)
- [Adapter contract](#adapter-contract)
- [Adapter resolution](#adapter-resolution)
- [JSON output contract](#json-output-contract)
- [ID grammar](#id-grammar)
- [Exit codes](#exit-codes)
- [Lease protocol](#lease-protocol)
- [Containers and state](#containers-and-state)
  - [Multi-provider topology: the role-split model (recorded decision, not yet built)](#multi-provider-topology-the-role-split-model-recorded-decision-not-yet-built)
- [Capabilities manifest](#capabilities-manifest)
  - [Contract-version handshake](#contract-version-handshake)
- [Change links](#change-links)
- [Identity routing (GitHub adapter)](#identity-routing-github-adapter)
- [local-markdown adapter](#local-markdown-adapter)
  - [Branch, worktree, and lease confinement](#branch-worktree-and-lease-confinement)
- [jira adapter](#jira-adapter)
- [linear adapter](#linear-adapter)
- [gitea adapter](#gitea-adapter)
- [Conformance](#conformance)

Provider-neutral CLI contract for work-item tracker operations. Skills and scripts call the
core dispatcher (`work-item-tracker.sh`) only; the bound provider adapter executes the
operation. The seam ships bundled with the `work-items` plugin and resolves plugin-dir
canonical with a project-root fallback (see "Adapter resolution"). Direction locked by
[ADR 0014](../../../../docs/adr/0014-resolve-seam-engine-plugin-canonical-and-adapters-consumer-first.md).

## Prerequisites

- `jq` on PATH (all providers). When it is missing, the verb exits `3` with an actionable message.
- `gh` on PATH when the bound provider is `github` and the verb shells out. When it is missing,
  the verb exits `3`. `capabilities` is the one exception: it reads the adapter manifest and never
  invokes `gh`, so it answers without the binary.
- `gh` ≥ **2.94** additionally for the paths that use the native sub-issue/dependency
  surface: the `--parent`, `--blocked-by`, `--add-blocked-by` flags and the `blockedBy`,
  `parent`, `subIssues` `--json` fields. Too old → exit `3` naming the flag (or the
  verb). That is `link-blocks`, `add-sub-item`, `list-sub-items`, `list-items` (which
  requests `--json blockedBy`), `list-frontier` (which gates through whichever list verb
  it resolves to), and `create-item` only when `--parent` or `--blocked-by` is passed.
  A plain `create-item` (title, body, labels, `--type`, repo) and `get-item` run on an older `gh`:
  `get-item` omits the native `--json` fields, so `parent_id` is `null`, `blocked_by_count`
  and `blocked_by_wont_do_count` are `0`, and `type` is `null`. `--type` is not a dispatcher floor: the GitHub adapter
  drops the 2.94 `gh issue create --type` flag and applies the coarse `type:` label. The lease verbs (`claim`, `renew-lease`, `release`, `reclaim`) read
  assignees and comments only. `capabilities` never shells out. The dispatcher gates
  before dispatch.
- `curl` on PATH when the bound provider is `jira` (Cloud REST v3 over HTTPS). The jira
  adapter gates on it at call time (exit `3`), not the dispatcher, for minimal shared-code
  blast radius.

### Degradation without `gh` (cloud / MCP-only sessions)

Some execution environments have GitHub access but no `gh` binary, so their GitHub surface is MCP
tools (model-plane, not shell-plane). Anthropic-hosted cloud sessions are not that case by
default, since `gh` is in their
[installed tools](https://code.claude.com/docs/en/cloud-environments#installed-tools), but their
[GitHub proxy](https://code.claude.com/docs/en/cloud-environments#github-proxy) refuses
GraphQL-backed `gh` calls, so a verb that makes one fails there even with `gh` present. In a
session with no `gh` the
seam **cannot run any `github` verb that shells out**, reads and writes alike: the
dispatcher's presence gate exits `3` (the same first-run signal as a missing binding), and
there is deliberately no silent fallback to another provider (the binding names the
coordination surface; "Offline role activates only by manual binding switch" applies to
degradation too). `capabilities` is the sole verb that still answers, since it reads the
adapter manifest rather than the provider.

**A too-old `gh` degrades differently from an absent one.** Where the binary is present but
below 2.94, only the native-surface paths above are refused; the lease verbs, `get-item`,
and a `create-item` with no gated flags still run, so such a session can file a plain
item and hold a race-safe claim even though it cannot attach sub-issue or dependency
edges or derive a frontier. Selection has to come from elsewhere (an operator-named item,
or a list taken through another GitHub surface), but the claim itself is not degraded, and
an item worked this way is not the unclaimed-coordination case the backfill ritual below
describes.

Evaluated fallbacks, decided as follows:

- **REST fallback inside the `github` adapter (`curl`): explicitly deferred.** It would
  duplicate `gh`'s auth, pagination, and endpoint surface inside the adapter, and would
  silently fork identity routing ("Identity routing (GitHub adapter)": the bot wrapper
  wraps `gh`, not raw HTTP). The native sub-issue/dependency surface is exactly what
  gates `gh ≥ 2.94`; re-deriving it over raw REST is a second implementation to keep
  conformant. Revisit if gh-less environments become a primary execution surface rather
  than an occasional one.
- **MCP tools as an adapter: rejected.** Adapters are shell verb-scripts; MCP tools are
  callable only by the model, so a shell seam cannot invoke them. A session with MCP-only
  GitHub access already has item CRUD through those tools directly. What it loses is the
  seam's value-add (leases, frontier derivation, normalization, conformance).

**Supported path: the backfill ritual.** A `gh`-less session that must publish anyway
publishes through whatever GitHub surface it has, and:

1. records every blocking edge as a structured body line, `Blocked by: <qualified id>`
   ("ID grammar"; bare `#123` is never persisted), and parent linkage via the provider
   surface where it exists (MCP has native sub-issue support);
2. leaves one provenance comment on the container naming the edges awaiting native
   backfill;
3. the next session with `gh ≥ 2.94` replays the recorded edges through the seam
   (`link-blocks` / `add-sub-item`) and strikes the note.

Leases are not part of the ritual: a `gh`-less session must not simulate claims by
body-editing. Claim/renew/reclaim stay seam-only, so an item worked this way is picked up
as unclaimed coordination (acceptable for a publish, wrong for contended work).

## Setup (binding file)

The repo binds exactly ONE active provider under the `tracker` key of `<home>/work-items.yaml`
(tracked, since which tracker a repo uses is repo-scoped), checked against
[`work-items.schema.json`](../../schemas/work-items.schema.json). `<home>` is the convention home
the repository binds in the pointer region of `AGENTS.md` or `CLAUDE.md`, read with the plugin's
copy of `resolve-convention-home.sh`; `docs/conventions` when the repository binds none. Layering
and location follow
[ADR 0075](../../../../docs/adr/0075-resolve-plugin-settings-through-one-four-layer-cascade-and-a-bound-convention-home.md):
one team layer in the home, one gitignored personal override
beside it, deliberately no user-global layer. The seam turns the `tracker` mapping into one
JSON object, so every adapter reads the same effective JSON.

```yaml
tracker:
  schema_version: "1.0"
  provider: github
  docs: Work-item tracker binding, see the work-items plugin's tools/work-item-tracker/CONTRACT.md (Setup)
  config:
    lease_ttl_hours: 24
```

The seam reads the file with the plugin's copy of `yaml-subset.awk`, the repository's YAML
subset parser. A plain `null`, `Null`, `NULL` or `~` after a key or a list dash reads as a JSON
`null`; quoted, or inside a flow list (`[null]`), it stays text. Every other scalar reads as a
string (the parser drops quotes, so a quoted id stays
the id), and every reader takes a number or boolean as text. An empty flow sequence (`[]`)
reads as an empty array, as JSON writes it, so `done_category_keys: []` is
present and judged like the JSON value (jira rejects an empty set) instead of taking the
default, and `wont_do: []` keeps its key. A key with no value reads
as absent, as though left out, not as a JSON `null`. A key under `tracker` that the
schema does not declare, a document the parser rejects (named by file and line), or a rejected
value (named by file, key and value; the personal override when it set the value) is exit `3`.

- **No binding.** When `<home>/work-items.yaml` sets no `tracker` key, the repository
  declined a home, or no home applies (the root is `$HOME`, an ancestor of `$HOME`, or not
  inside a git work tree), nothing binds and every verb exits `3`. The message
  (`wit_no_binding_reason` in `lib/binding.sh`) names `/work-items:setup apply` as the fix.
  A repo-root `.work-item-tracker.json`, the retired binding file, no longer binds; when one
  is present the message names it, and `apply` copies it under `tracker:`. A
  `work-items.yaml` that does not parse is still read as the binding and fails. A broken
  pointer region is reported on stderr, the seam then finds no binding, and the message names
  `/work-items:setup check` instead; missing shared resolver copies name a plugin reinstall.
- Discovery: the binding resolves from the **repo root**, meaning `${CLAUDE_PROJECT_DIR}` when
  set, else `git rev-parse --show-toplevel`. Whichever of the two resolves, that one value
  governs ALL of the seam's repo-relative resolution (binding read, consumer-local adapter
  dirs, the github adapter's bot-wrapper lookup), so a bare shell that finds the binding also
  finds consumer-local adapters. The two are **not interchangeable**: inside a git worktree
  the toplevel is the worktree's own directory while `${CLAUDE_PROJECT_DIR}` stays the
  directory the session started in, so a caller that sets the var and a caller that does not
  can anchor at different roots for the same checkout. Today that is latent: this seam ships
  no hooks and the var is unset in a plain shell, so the toplevel branch is what runs. But a
  consumer that installs a SessionStart hook while working in worktrees makes it live. Resolve
  the anchor once per invocation and pass it down; never re-resolve it by a different branch
  partway through. Discovery is deliberately not a CWD-to-filesystem-root climb: a stray
  ancestor/home binding would silently capture every repo beneath it. Nested
  per-subdirectory bindings are unsupported until requested. Env override
  `WORK_ITEM_TRACKER_BINDING=<path>` (tests, conformance).
- **Personal override**: an optional gitignored file beside the team binding,
  `<home>/work-items.local.yaml` (its `tracker` mapping) beside a YAML binding, or
  `.work-item-tracker.local.json` beside a JSON file the env override names
  (`wit_override_path` in `lib/binding.sh`),
  merges **per-key over an allowlist, deny-by-default**. A personal override with no `tracker` key changes nothing. Overridable keys:
  `config.lease_ttl_hours`, `config.lease_ttl_minutes` (TTL travels inside each lease
  record, so a per-user value is coherent), the auth-identity keys of every credentialed
  adapter, namely `config.jira.auth_email`, `config.jira.auth_env`, `config.linear.auth_env`, and
  `config.gitea.auth_env` (auth identity is per-account, and each of those adapters reads its
  credential from the merged view), and the self-describing `docs`
  pointer. Everything else is shared coordination state and team-layer-only: `provider`,
  `config.role_labels`, `config.container_label`, the hold lists (`config.hold_labels`,
  `config.hold_states`), `config.wayfind_label_prefix`, `config.storage_dir`,
  `config.jira.site`/`project_keys`, the JQL-shaping keys, and the won't-do classifiers
  `config.jira.resolutions` and `config.github.wont_do_labels`. A personal override value for any such key is a
  configuration error (exit `3`, naming the offending keys), never a merge, including a
  non-allowlisted key holding an empty object (only allowlisted-prefix scaffolding like
  `{"config":{}}` is inert). Allowlisted keys hold scalars: an object or array value at an
  allowlisted key is likewise a configuration error, and an explicitly `null` value merges by
  presence and is judged by normal binding validation, exactly as if the team file carried
  it, never a silent fallback to the team value either way. A personal
  `provider` value is structurally foreclosed: leases, labels, and frontier state live
  provider-side, so a personal binding would fracture the team's coordination surface.
  There is deliberately no user-global (`~/.claude/...`) layer for the same reason. The
  legacy personal override's gitignore line is appended, announced, by `/work-items:setup apply`,
  because that root-level file is outside the marketplace's `.claude/**/*.local.*`
  convention line.
- Optional `docs` (either layer): a free-form self-describing pointer naming what the file
  is and where its contract lives, so the binding file explains itself to a teammate who
  finds it. `/work-items:setup` writes it by default; the seam never reads it.
- Owner/repo are never recorded in the binding. The GitHub adapter derives them at runtime with
  its copy of the shared `target-repo.sh` (canonical `lib/target-repo.sh`), the resolver
  `/source-control:pull-request` uses: `GH_REPO` first; then, when the remotes name two or more
  GitHub repositories, the one you can push to whose parent is the recorded gh default or another
  remote's repository (so a fork checkout targets the fork, even after a stock `gh repo clone`
  recorded `upstream` as gh's default); then the remote `gh repo set-default` recorded; then the
  one GitHub repository the remotes name. Remotes naming two or more GitHub repositories, none a
  pushable fork of another, with no default recorded exit `3` with the
  `gh repo set-default <owner>/<repo>` fix, instead of letting gh pick one by remote name. Creating
  an item, with or without `--repo`, also exits `3` when GitHub reports you cannot push to the
  repository, so someone else's repository never receives your items (skipped inside GitHub
  Actions, where a lane's token may file issues without push access). Each
  resolution prints `target repository: <owner>/<repo>` on stderr. `/work-items:setup check`
  reports the same cases before any write. Verbs that need a repo context accept an explicit
  `--repo <owner>/<repo>` override (conformance, cross-repo tooling). Pointer:
  [`gh repo set-default`](https://cli.github.com/manual/gh_repo_set-default); as of 2026-11-11
  (gh 2.103.3); recheck when a gh release changes how commands pick the base repository.
- No binding found → exit `3` and stderr points here; the seam runs no inline wizard. The
  `work-items` plugin's setup skill (`/work-items:setup`) seeds this file, provider + non-secret
  config, as the once-per-repo binding step.
- The lease TTL has no baked default: `config.lease_ttl_hours` (lease TTL, hours) is
  required; a binding without it is invalid (exit `3`). Optional `config.lease_ttl_minutes`
  (0–59 additive minutes; default `0`) combines with `lease_ttl_hours` for sub-hour leases.
- `config.storage_dir` is required when `provider` is `local-markdown` (no baked default).

## Verbs (core public surface)

```text
work-item-tracker.sh create-item --title <t> [--body <b> | --body-file <path>] [--labels a,b] [--type <name>] [--parent <id>] [--blocked-by <id>[,<id>]] [--native-status <name>] [--repo <o>/<r>]
work-item-tracker.sh get-item <id> [--history]
work-item-tracker.sh claim <id> [--ttl-hours <n>] [--ttl-minutes <n>] [--session-id <s>] [--holder <h>] [--lease-only] [--phase <kind>]
work-item-tracker.sh renew-lease <id> --lease-comment-id <n>
work-item-tracker.sh release <id> --lease-comment-id <n> [--holder <h>]
work-item-tracker.sh reclaim <id>
work-item-tracker.sh link-blocks <id> --blocked-by <id>
work-item-tracker.sh add-sub-item <id> --parent <id>
work-item-tracker.sh list-sub-items <parent-id> [--state open|closed|all]
work-item-tracker.sh list-items [--state open|closed|all] [--repo <o>/<r>] [--label <name>]
work-item-tracker.sh list-frontier [--autonomous] [--parent <container-id>] [--repo <o>/<r>] [--label <name>]
work-item-tracker.sh label-provenance <id> --label <name> [--label <name> ...]
work-item-tracker.sh set-fields <id> --field <field-id>=<option-id> [--field <field-id>=<option-id> ...]
work-item-tracker.sh set-labels <id> [--add <a,b>] [--remove <c,d>]
work-item-tracker.sh set-native-status <id> --status <name>
work-item-tracker.sh set-status <id> <state>
work-item-tracker.sh get-field-options --field <name-or-id> [--repo <o>/<r>]
work-item-tracker.sh get-statuses --field <name> <id>...
work-item-tracker.sh status-storage [--repo <o>/<r>]
work-item-tracker.sh change-link (<id> | --branch-ref <ref> | --branch <name>) [--repo <o>/<r>]
work-item-tracker.sh add-recurrence <id> --source-link <url> --note <text>
work-item-tracker.sh put-artifact <id> (--body-file <path> | --body <text> | --url <url>) [--name <name>] [--type generic|plan|embedded_html] [--artifact <number>]
work-item-tracker.sh list-artifacts <id> [--type generic|plan|link|embedded_html] [--limit <n>]
work-item-tracker.sh get-artifact <id> (--artifact <number> | --name <name>) [--version <n>] [--versions]
work-item-tracker.sh link-relates <id> --related-to <id>
work-item-tracker.sh unlink-relates <id> --related-to <id>
work-item-tracker.sh list-relates <id>
work-item-tracker.sh wayfind-labels
work-item-tracker.sh capabilities
```

`wayfind-labels` is a core-side read of the binding, the one place `/planning:wayfind` learns its
labels: it prints `{schema_version, prefix, prefix_source, human_gated, human_gated_source}`, the
`config.wayfind_label_prefix` and `config.role_labels.human-gated` values the seam resolves, each
source `binding` or `default`. It resolves the convention home first (`wit_convention_home`) and
fails closed: a broken pointer, a declined home, a root no home applies to, or missing shared
copies exits `3` with nothing on stdout, as does an invalid binding or a
`WORK_ITEM_TRACKER_BINDING` naming a missing file. A home with no binding prints both defaults.

`add-recurrence` records that a signal was seen again on an item, keyed by the signal's source
link, so a lane that sees one signal twice records it once. `--source-link` is an `http` or
`https` URL with no whitespace, and `--note` is non-empty text; anything else exits `2`. The
adapter writes one recurrence marker, `<!-- work-item-recurrence v1 {"source_link", "note",
"recorded_at"} -->`, with every `>` in the JSON written as its unicode escape (backslash, then `u003e`) so a link or note cannot end
the comment early. **No-op rule:** when the item already carries a marker whose `source_link`
equals `--source-link` exactly, the verb writes nothing and exits `0` with `recorded: false`;
otherwise it writes the marker and reports `recorded: true`. An item that does not exist exits
`5`. GitHub posts the marker as the first line of an issue comment, the note below it, and counts
an existing marker only from the authors a lease comment counts from ("Lease protocol"), since
anyone can comment on a public repository. local-markdown appends the marker line to the item
file. The check and the write are two calls with no compare-and-set, so two concurrent calls
with one link can both write. An adapter that declares no `add-recurrence` key exits `6`.

`put-artifact`, `list-artifacts`, and `get-artifact` store, enumerate, and retrieve structured
item artifacts (Markdown documents, plans, HTML reports, and links). `put-artifact` upserts by
exact `--name` (defaulting to the basename of `--body-file`) or updates an explicit `--artifact
<number>` in place so revision history stays non-destructive; trying to change an existing
artifact's type exits `7`. `get-artifact` reads the current body by `--artifact` or `--name`,
includes revision metadata with `--versions`, and fetches an earlier revision with `--version <n>`.
Only the GitHub adapter implements these verbs today, wrapping `gh issue artifact`. When the local
`gh` binary lacks `issue artifact`, or the repository returns HTTP `403` (non-rate-limit) or `404`
on an existing item, the verb exits `6` and emits `{schema_version, id, available: false, reason,
fallback: "comment"}` so callers fall back to an issue comment without failing on
un-converged hosts. Missing items or artifacts still exit `5`, auth errors exit `4`, and rate
limits exit `8` (or `4` on a rate-limited `403`).

`link-relates`, `unlink-relates`, and `list-relates` manage symmetric non-blocking "Relates to"
edges between two items (distinct from blocking dependencies in `link-blocks`). Relating an item
to itself exits `2`. Only the GitHub adapter implements them today (`addRelatesTo` /
`removeRelatesTo` GraphQL mutations and paginated REST `GET .../relates_to`). When the feature is
unavailable in the session or repository (GraphQL-refusing cloud session on writes, missing
mutation, HTTP `403` non-rate-limit, or `404` on an existing item), the verb exits `6` and emits
`{schema_version, id, available: false, reason, fallback: "refs-comment"}` so callers fall back
to a `Refs` mention. An adapter that declares any of these six verbs `false` (or omits
them) exits `6` at the dispatcher.

`get-item <id> --history` adds `state_history` to the item object: when the item was closed and
reopened. It costs one more provider read, so only a caller that asks pays it; `list-items`,
`list-sub-items` and `list-frontier` never read it. The flag is core-gated like `--label`: core
hands `--history` to an adapter only when its manifest declares `features.state_history: true`, and
that adapter emits `{available: true, events: [{state, at, actor}], reopen_count, reason: null}`,
`events` oldest first, each `state` `closed` or `reopened`, `at` a UTC timestamp, `actor` a login or
`null`, `reopen_count` the number of `reopened` events. For any other adapter, core runs the plain
`get-item` and adds `{available: false, events: null, reopen_count: null, reason: "state history not
available for provider '<provider>'"}`, so a caller tells "cannot know" apart from `events: []`,
which means the item was never closed. A failed history read exits with the mapped code and prints
no item, never an empty history. GitHub reads the issue timeline's `closed` and `reopened` events
over REST (`GET /repos/{owner}/{repo}/issues/{number}/timeline`, paginated), so the read also works
in a session whose proxy refuses GraphQL (pointer:
[issue event types](https://docs.github.com/en/rest/using-the-rest-api/issue-event-types)).
local-markdown and the jira, gitea and linear seeds
declare no state history.

`create-item --body-file <path>` is core-side: the dispatcher reads the file and hands the adapter
`--body <content>`, so adapters implement only `--body`. It lets a caller pass a body with no
command substitution, a shape a worktree-isolated session refuses. `--body` together with
`--body-file`, or a path that is not a readable, non-empty file, exits `2`.

On GitHub, when the owner has a `Work status` issue field, `create-item` writes a `--labels` entry
that names one of its options (bare, or as `status: <option>`) to that field instead of as a label:
a hold state first, else the first such entry. An entry that is the `human-gated` or `owner-decision`
role label, or that role's default name, names whichever of the two the field has as a hold state,
and stays a label when neither is. Every other label is applied as given. It reads the
field only when an entry is a known status name (a hold state, either of those role labels, `agent-ready`, `needs-triage`,
`confirmed`, `ready`, `deferred`, or any `status: <name>`); a failed read other than a 404 then
creates nothing and exits with the mapped error code (`4` on a 401 or 403). When the field write
fails after the issue is created, it applies those entries as labels instead and exits `0`, or `1`
when the value it could not write is a hold state, printing the created item; when
that label write fails too, it prints the created item and exits `1`, never the retryable `8`, so a
retry cannot file a duplicate. When a requested status is a hold state, it creates the item with
a hold label as well, so the item is held from creation: the owner-decision role label when the hold
state is the owner-decision state, no requested entry is the human-gated role, that label is one of the hold labels (`config.hold_labels`,
else their defaults) and neither `--repo` nor `GH_REPO` names a repository other than the checkout's, otherwise the
human-gated role label. It removes that label once the Work
status is written, unless the binding sets `config.github.status_trust`: there a Work status
set by an untrusted actor holds nothing, so the label stays as the hold, and the person who resolves
the hold removes it. A failed removal is a warning. A requested label that is no Work status option
stays, and when it is that hold label, in any letter case, it stands in for it. The REST create sets labels only for
a token with push access and drops them silently otherwise
([Create an issue](https://docs.github.com/en/rest/issues/issues#create-an-issue)), so with a
token without push access the item is held only once its Work status is written (and, under
`status_trust`, only for a trusted actor). Before the native create, which refuses
a label the repository lacks, it reads that label and makes it when missing; when it can do neither for the owner-decision label,
it warns and does the same for the human-gated one; when it can do neither for that,
it warns, naming the failed read or make, and creates the item without it, held by its Work status
alone; under `status_trust`, where that holds only for a trusted actor, it applies the label after
the create and exits `1` with the item printed when it cannot. When that create falls back to the
REST create, the REST create carries the label. If the Work status write then
fails, it applies the other entries, then that label in a request of its own, so one failed request
leaves the other applied. After a failed hold-state
write the label stays, holding the item while its Work status is unset, and it exits before any
native-status write: the person who sets the Work status by hand sets that too, and removes that
hold label unless the item was asked to carry it. A caller that gets exit `1` with a printed
item reports that item and does not create it again. Exit `1` with no printed item, after a
create returned a URL or number it cannot read, means the item may exist and, when the requested status is a
hold state, may be unheld: the caller does not create it again. A run that stops with exit `2`
after the native create refuses, such as a `--parent` or `--blocked-by` item with no REST fallback,
may leave the repository hold label it made.

`create-item --parent <id>` creates nothing when the parent already has a child with the same
title (exact after trimming leading and trailing whitespace from both) that is open, or
was closed within the last 24 hours. It then exits `0`, prints that child's normalized item
object, and names the child on stderr. A child closed earlier does not block a new create. This
makes a retried or repeated publish of one plan file each child once. Without `--parent`, every
call creates an item. The check is one read of the parent's children before the write, with no
compare-and-set, so two calls that run at the same moment can still both create. GitHub reads the
parent's sub-issues in the target repository with their `closedAt` in one GraphQL query;
local-markdown reads each child's `closed_at` frontmatter field, which only the file edit that
closes the item sets (see "local-markdown adapter"), and a closed child without one counts as
closed earlier. The linear seed reads the parent's `children`, paged, with each child's
`completedAt` and `canceledAt`, and takes the later one that is set as the close time; a closed
child with neither counts as closed earlier. The gitea seed refuses `--parent`.

`label-provenance` answers who applied each named label and whether that person may grant
admission. For every `--label`, the adapter takes the most recent application of that label
(GitHub: the latest `labeled` event on the issue timeline by `created_at`), reads the actor's
repository permission, and marks the label `trusted` only when that permission is `admin` or
`write` (GitHub: the response's `permission` field, never `role_name`, because the trust rule
compares against a fixed set of roles and `role_name` can name a custom role; how each role
reads in that field is at the pointer:
[Get repository permissions for a user](https://docs.github.com/en/rest/collaborators/collaborators#get-repository-permissions-for-a-user)). Each row carries the
application's time as `at`. The adapter also reads when the item's body was last edited (GitHub:
GraphQL `lastEditedAt`, since REST carries no edit time: the
[issue event types](https://docs.github.com/en/rest/using-the-rest-api/issue-event-types) list no
body-edit event, and `renamed` covers only the title, as of 2026-10-31) and reports it as `body_edit`;
`after_admission` is `true` when that edit is later than the latest `at` of the named labels,
because a body rewritten after the labeler read it is not the body the labeler admitted.
`admitted` is `true` only when every named label is trusted and `after_admission` is `false`; a
trusted re-application after the edit admits the edited body. A label with no application event,
an actor with no usable login, and a permission read that fails or returns no permission each
yield an untrusted row with its `reason`; a failed or empty edit-time read sets `after_admission`
to `null` with its `reason` and refuses, which the work-loop escalates to human attention once,
as it does an edit after admission, rather than refusing it again each cycle; a failed timeline
read exits with the mapped code and emits no result. The work-loop
admission gate admits an item only on exit `0` with `admitted: true`, so an adapter that declares
no `label-provenance` key (the gate reads an absent key as `false`, exit `6`) fails closed. Only
the GitHub adapter implements it today.

`set-fields` sets single-select issue fields by option id, every `--field` in one write that
leaves the item's other fields as they are. An option id that is not one of its field's options
exits `5` before anything is written. It prints `{schema_version, id, fields: [{field_id,
option_id, value}]}`, where `value` is the option's name. Only the GitHub adapter implements it,
for organization issue fields: it reads the options from `GET /orgs/{org}/issue-fields`, which
needs `read:org` on an OAuth or classic token, and writes names, since the REST write takes the
option's name (pointer:
[issue field values](https://docs.github.com/en/rest/issues/issue-field-values) and
[organization issue fields](https://docs.github.com/en/rest/orgs/issue-fields); as of
2026-10-18, recheck trigger: the write starts taking option ids, or the listing's permission
changes). An adapter that declares no `set-fields` key exits `6`.

`set-native-status` updates an item's provider-native lifecycle status (distinct from the `Work status`
organization issue field used for trusted admission and holds). `--status` takes a non-empty status
name string (never a numeric id; purely numeric values exit `2`). On GitHub, it sends REST
`PATCH /repos/{owner}/{repo}/issues/{number}` with `status=<name>`, which runs in both standard and
cloud sessions, and emits `{schema_version, id, status, available: true, updated: true}`. When the
repository is not enrolled or rejects the write (HTTP `422`, HTTP `403` non-rate-limit, HTTP `404`
on an existing item, or an HTTP `200` response that returns no `status` object), it exits `6` with
`{schema_version, id, status: null, available: false, updated: false, reason, fallback: "none"}` so
callers degrade cleanly without failing the primary transition. Missing items still exit `5`, auth
failures exit `4`, and rate limits exit `8` (or `4` on a rate-limited `403`). An adapter that
declares `set-native-status: false` (or omits it) exits `6` at the dispatcher.

Dual-write transitions in the GitHub adapter keep `Work status` and trusted-actor verification
untouched while updating native lifecycle status best-effort (never failing the primary verb):
`create-item` applies `--native-status <name>` when given, applies `Todo` when labels include the
resolved autonomous-eligible or session-owned role label or `status: ready`, and otherwise keeps
GitHub's default `Backlog`; `claim` writes `In progress` after winning an implementation claim
(skipped for `--phase triage` and `--phase discovery`); closing flows call `set-native-status` with
`Done`, `Not planned`, or `Duplicate` after close and ignore exit `6`.

`get-field-options` is the read-only counterpart of `set-fields`: it lists the options of one
single-select issue field, so a caller such as planning's Work size can use a tracker's own size
values. `--field` is the field's exact name or its numeric id; `--repo` picks the repository whose
organization is read (default: the working directory's remote). It prints `{schema_version, field,
field_id, options: [{id, name}]}`, where `field_id` is the matched field's numeric id (the id
`set-fields` takes) or `null` when the organization has no such field. A field the organization
does not have, or one with no options, prints an empty `options` list and exits `0`; a caller that gets one falls back to its own defaults. Only the
GitHub adapter implements it, from the same `GET /orgs/{org}/issue-fields` listing `set-fields`
validates against (same `read:org` need). An adapter that declares no `get-field-options` key exits
`6`, which a caller reads as "unsupported", not as a failure. Label groups are not read by this verb.

`get-statuses` reads, for each `<id>`, the item's value of one single-select issue field, by its
exact name: the autonomous frontier asks for `Work status`, `/work-items:work` for `Priority`. It prints `{schema_version,
statuses: {"<id>": "<option name>" | null}}`, null for an item whose field is unset. Only the
GitHub adapter implements it, from GraphQL `Issue.issueFieldValues`, one query per repository per
100 items, so a session whose proxy refuses GraphQL exits `3`. When the binding sets
`config.github.status_trust` and the field is `Work status`, the GitHub adapter answers only values a trusted account set: the
state the newest counted field event left, or null when that event removed the value, so an
uncounted change neither sets nor clears a counted state. A missing or invalid trust
configuration exits `3`; a read whose window may hide the counted event, or a counted state the
model does not map, exits `1` (adapter README "Work status trust"). Without that key the read is
plain. An adapter that declares no `get-statuses` key exits `6`.

`status-storage` is a core-side derivation that reports where the tracker stores an item's
status: in the `Work status` single-select issue field, or in labels. No adapter implements it,
so it needs no manifest key. It prints `{schema_version, storage, field, reason}`, where
`storage` is `field` or `labels`, `field` is `"Work status"` when `storage` is `field` and
`null` otherwise, and `reason` is free text saying why. Core runs the adapter's
`get-field-options --field "Work status"` (passing `--repo` on) and reports `field` when that
lists at least one option. It reports `labels`, exit `0`, when the adapter declares no
`get-field-options` (`local-markdown` always lands here), when the listing has no such field
or the field has no options, and when the read is refused: exit `5`, or exit `4` for an HTTP
403 that is not a rate limit (on GitHub: a user-owned repository has no organization listing,
and a token without `read:org` cannot read it). Without `--repo`, a refused read of the working
directory's repository lands here too. Any other failure, such as a rate limit, a session that
is not logged in, or exit `8` for an unreachable provider, exits with the adapter's code and
its stderr, since a provider that did not answer has not said status lives in labels.

`set-labels <id> [--add <a,b>] [--remove <c,d>]` adds and/or removes comma-separated labels on an
existing item, skipping labels already present or absent, and emits
`{schema_version, id, added, removed, labels}`. An adapter that declares `set-labels: false` (or
omits it) exits `6` at the dispatcher.

`set-status <id> <state>` is a core-side derivation that writes an item's lifecycle status or
human hold through whichever storage `status-storage` reports for the item's repository, so
callers never pick between org fields and labels by hand. On `field` storage, core resolves
`<state>` against the `Work status` field's options (honoring `config.role_labels` aliases
`human-gated`, `owner-decision`, and `autonomous-eligible`), writes it via `set-fields` with no
mirror status label, exits `5` when no option matches, and reports `held` against
`config.hold_states`. On `labels` storage, core maps canonical roles through `config.role_labels`,
removes conflicting status and `config.hold_labels` labels while adding the target label via
`set-labels` (exiting `6` if the adapter does not declare `set-labels`), and reports `held`
against `config.hold_labels` and the `human-gated` role label. It emits
`{schema_version, id, storage, state, field, field_id, option_id, held, label, removed_labels}`.

`claim --ttl-minutes <n>` (0–59) **adds to** `--ttl-hours`, it never replaces it: `--ttl-hours 24
--ttl-minutes 30` is a 24.5-hour lease. For a sub-hour lease pass `--ttl-hours 0 --ttl-minutes <n>`.

`list-sub-items` enumerates a container's **direct** children as full normalized item objects
(same envelope as `list-items`), each carrying the container as its `parent_id`. It is a raw
enumeration: closed children and nested-container children are kept (the closed-children
invariant check and sub-map traversal both need them); frontier filtering is the separate
core-side step below. The container is addressed by its qualified id, which carries the repo, so
there is no `--repo` flag. `--state` defaults to `all`.

`list-items` is the adapter's raw listing (below) passed through the core: `--state` defaults to
`open`, and the envelope, `truncated` included, is the adapter's.

`--label <name>` (on `list-items` and `list-frontier`) keeps only items carrying exactly that
label. When the adapter declares `features.list_items_label_filter`, core hands it `--label`, so
the provider filters and `limits.list_items_max` counts only labeled items. Either way core then
keeps exact matches itself, which is the whole filter for an adapter without the feature and a
guard against a provider whose label match is looser (case-insensitive, comma-split, or dropping
a label the repository lacks). Filtering never clears `truncated`: an unfiltered listing past the
ceiling stays truncated after the filter, because a labeled item may sit past the ceiling. With
`--parent`, the label is filtered core-side only.

`list-frontier` is a core-side derivation (no provider has a native counterpart): it calls
the adapter's `list-items` and filters `state == open` AND `blocked_by_count == 0` (so a
blocker closed as won't-do keeps its dependent off the frontier) AND no
assignee AND not a container (a container item is never its own frontier item, see
"Containers and state") AND no label starting with the wayfind prefix (`config.wayfind_label_prefix`,
default `wayfind:`; a wayfind map item belongs to
`/planning:wayfind`, never to `/work-items:work`). With `--autonomous`, items labeled
`needs-human` or with the `human-gated` role label are additionally excluded, as are items carrying the `session-owned` role label
(`config.role_labels["session-owned"]`, default `session-owned`), which a local session works itself,
and items carrying the **human-floor class**
label `provenance: untrusted` (C5) or the
`provenance: signal` label, which are human-gated regardless of any other signal, and items carrying a hold label
(`config.hold_labels`, default `needs-owner-decision`, `needs-reporter-info`, `needs-spec` and the `owner-decision` role label),
which wait on a person. Every label and the wayfind prefix match in any letter case; a Work status matches
its hold state exactly. When `status-storage` reports `field` and the adapter declares `get-statuses`, core attaches each
open, unblocked, unassigned item's `Work status` as `status` (unset counts as no `status`) and
applies the single status-and-hold rule stated in
[`../../reference/tracker-seam.md`](../../reference/tracker-seam.md) ("Reading an item's status"):
a set `status` decides holds alone via `config.hold_states` while status/hold labels hold nothing
(`session-owned` and provenance labels still exclude it); an unset `status` falls back to label
holds. Core checks no setter; it takes each value `get-statuses` answers, which counts only trusted
setters when the binding configures `config.github.status_trust` (`get-statuses` above). A
`get-statuses` read that fails, or a `status-storage` read the provider did not answer, prints one
line on stderr and exits with the adapter's code, with no envelope on stdout, so an autonomous
caller reads nothing it cannot trust; an answer without a `statuses` object exits `1`. `labels`
storage, and an adapter that declares no `get-statuses`, read no status and pass through. The
default frontier reads no status. The floor wins over the autonomous-eligible role label: an
item carrying both is contradictory, and resolving it against the floor is what keeps a
worker from claiming and then escalating it once per lane pass. No other work class is
floored, and neither is an item with no `work-class:` label: work class is not an admission
gate. The floor is autonomous-only: the default (attended) frontier still surfaces these items, so they
never become unreachable. The filter runs core-side over the labels `list-items` already
returns; provider search syntax never leaves the adapter. With `--parent <container-id>` the frontier is scoped
to one container: core reads the adapter's `list-sub-items` for that container instead of the
repo-global `list-items`, then applies the identical filter (so a nested sub-map among the
children is likewise excluded). `--parent` gates on the adapter's `list-sub-items` capability,
not `list-items`. `--repo` is incompatible with `--parent`: a container is addressed by its
qualified id, which already carries the repo, so `--repo` cannot re-target a container-scoped
frontier. Passing both is a usage error (exit `2`), not a silent drop.

## Adapter contract

Adapters live at `adapters/<provider>/` as verb-per-script (`<verb>.sh`) plus a
`capabilities.json` manifest. Adapter verb set = core public set **minus the core-derived
`list-frontier`, `status-storage`, `set-status` and `wayfind-labels`** (`list-items` and `list-sub-items` are both core and
adapter verbs: each has a native counterpart, unlike the core-derived `list-frontier`):

```text
adapters/<provider>/list-items.sh [--state open|closed|all] [--repo <o>/<r>] [--label <name>]
adapters/<provider>/list-sub-items.sh <parent-id> [--state open|closed|all]
```

- `list-items` returns raw candidates (state, assignees, labels, blocker counts) and
  MUST have explicit pagination semantics: fetch up to the `limits.list_items_max`
  declared in its `capabilities.json` (never a client default: `gh` truncates silently at its
  default cap, read at [gh issue list § Options](https://cli.github.com/manual/gh_issue_list#options)).
  Exceeding the ceiling is a documented truncation, not an error, and the
  envelope reports it: `truncated: true` when items past the ceiling exist and were not
  returned, `false` when the listing is complete. A listing that holds exactly
  `list_items_max` items is complete; an adapter that cannot tell the two apart (it
  stopped at the ceiling without learning whether more exist) reports `true`.
- The ceiling counts only items that match the request. `--state` belongs in the provider
  query wherever the provider can filter on it, never in a filter applied after the fetch:
  dropping closed items after counting them makes a tracker with many closed items read as
  truncated. An adapter MAY re-check state after the query as a guard.
- `--label <name>` is optional. An adapter that accepts it declares
  `features.list_items_label_filter: true` and puts the label in the provider query, so the
  ceiling counts labeled items only; it MAY match more loosely than exact, since core filters
  exactly afterward ("Verbs"), and it MAY refuse with exit `2` a label its provider cannot
  hold. An adapter without the feature never receives `--label`. Every bundled adapter and
  seed declares it: github (`gh issue list --label`, which gh serves from the search API; that API
  returns at most 1000 results, so a labeled listing that reaches 1000 reports `truncated: true`), gitea (the `labels` query parameter), jira
  (a `labels = "<name>"` JQL clause), linear (a `labels.some.name.eq` issue filter), and
  local-markdown (filtered in its walk before the ceiling check).
- `list-sub-items` returns the raw children of `<parent-id>` in the same `{items:[…]}`
  envelope, each item's `parent_id` set to the container. Where a provider's list surface
  omits parent linkage (GitHub's does, see "JSON output contract"), the adapter resolves
  children through the provider's native sub-item link (GitHub's `subIssues`) and intersects
  with `list-items` output; its truncation bound is therefore `list-items`' own
  (`limits.list_items_max`), safe while `sub_items_per_parent <= list_items_max`, and its
  `truncated` is the intersected `list-items` envelope's. A child in
  another repo is out of scope for this repo-keyed intersect (documented truncation, not an
  error, and not reported by `truncated`). A parent with no children returns an empty `items`
  array, never an error.
- An adapter MAY keep shared helpers (e.g. `common.sh`); only `<verb>.sh` files named in
  the manifest are contract surface.
- A verb declared `false` in the manifest exits `6` with a clear stderr message when
  invoked: degradation is explicit, never silent.

## Adapter resolution

The seam ships bundled with the `work-items` plugin and also runs from a consumer-vendored copy.
Two independent resolutions, deliberately opposite:

- **Seam code** (dispatcher, `lib/`, this contract): **plugin-dir canonical, project-root fallback.**
  A caller resolves `work-item-tracker.sh` from `${CLAUDE_PLUGIN_ROOT}/tools/work-item-tracker/` when
  that exists, else `${CLAUDE_PROJECT_DIR}/tools/work-item-tracker/`, so a consuming repo runs the
  plugin's engine by default and a vendored copy still works.
- **Adapters** (`adapters/<provider>/`): **consumer-local-first, plugin-bundled fallback; first match
  wins.** The plugin bundles two adapters, `github` and `local-markdown`. For the bound
  `<provider>`, the dispatcher searches
  `<repo root>/tools/work-item-tracker/adapters/<provider>/` first, then its own bundled
  `adapters/<provider>/`. The repo root is the same anchor the binding read resolved,
  `${CLAUDE_PROJECT_DIR}` when set, else the git toplevel, which can differ inside a worktree
  ("Setup (binding file)"). A consuming repo can thus add a provider the plugin
  does not ship, or shadow a bundled adapter with a local copy it owns fully, without forking the
  plugin. `WIT_ADAPTERS_DIR` overrides the search with a single explicit adapter root (tests,
  conformance).
- **Seeds** (`seeds/<provider>/`: `jira`, `gitea`, `linear`): **never dispatched from the plugin.**
  `/work-items:setup apply` runs `seed-copy.sh <provider>`, which copies the seed into
  `<repo root>/tools/work-item-tracker/adapters/<provider>/`, where the consumer owns it and the
  consumer-local search above finds it. A binding to a seeded provider with no copy exits `3`
  naming that setup step. The copy carries a `.seed-hash` record: on a re-run an untouched copy
  fast-forwards to the current seed and an edited one prints its diff and is left as it is
  (`seeds/README.md`). Versioning is the manifest's `schema_version` and the handshake below,
  with no header in the copied files.

The binding (`<home>/work-items.yaml`) and any consumer-local adapters live in the consuming repo
(the repo root above); the bundled engine and adapters live in the plugin (`${CLAUDE_PLUGIN_ROOT}`),
which is read-only and replaced on plugin update. No seam state is written there.

**`WIT_SEAM_LIB_DIR`**: the dispatcher exports its own `lib/` path before invoking any adapter verb
(each verb runs as a fresh `bash <verb>.sh`, so only exported vars cross). A consumer-local or
generated adapter sits in the consuming repo while the engine dispatching it lives in the plugin, so
that adapter's own `../../lib` points at a seam copy the consumer never vendored; sourcing
`${WIT_SEAM_LIB_DIR}` instead resolves the libs of the engine actually dispatching it, the same
engine its manifest handshook against a step earlier. A consumer-local adapter therefore does not
require vendoring the seam. Bundled adapters resolve relatively and ignore it; an adapter run
directly (outside the dispatcher) falls back to its own relative path. Seeds source it too, since a
copied seed is a consumer-local adapter.

## JSON output contract

- Every emitted JSON object (including every JSON Lines line, if streamed) carries
  `"schema_version": "<MAJOR.MINOR>"`, currently `"1.0"`. Minor bumps are
  additive/ignorable; major bumps are breaking.
- stdout carries JSON only; diagnostics go to stderr. stdout MUST NOT contain a carriage
  return (core strips CR from captured adapter output; conformance asserts).

Normalized item object:

```json
{
  "schema_version": "1.0",
  "id": "github:owner/repo#123",
  "title": "…",
  "state": "open",
  "assignees": ["login"],
  "labels": ["name"],
  "type": "Task",
  "blocked_by_count": 0,
  "blocked_by_wont_do_count": 0,
  "parent_id": null,
  "url": "https://…",
  "created_at": "2026-03-01T10:00:00Z",
  "milestone": null,
  "native_status": null
}
```

- `state` is normalized lowercase: `open` | `closed`.
- `native_status` is the provider's native lifecycle status name (on GitHub, e.g. `Backlog`,
  `Todo`, `In progress`, `In review`, `Done`, `Not planned`, `Duplicate`), or `null` when unset
  (such as pre-preview open issues) or unsupported. It stays separate from the `status` field that
  `list-frontier --autonomous` attaches from `Work status`. Additive field: an adapter written
  before it emits none, which a reader treats as `null`.
- `created_at` is when the provider created the item, in UTC to the second
  (`YYYY-MM-DDTHH:MM:SSZ`), so values from one adapter sort as text; `null` when the
  provider gives none or one the adapter cannot parse. Every bundled adapter and seed reads the
  provider's own creation time (github `createdAt`, gitea `created_at`, jira `created`,
  linear `createdAt`); local-markdown records one at `create-item`, and its items created
  before that read `null`. Additive field: an adapter written before it emits none, which a
  reader treats as `null`.
- `milestone` is the item's milestone title as the provider names it, or `null` when it has
  none. The GitHub adapter reads it; local-markdown and the gitea, jira and linear seeds always
  emit `null`. Additive field: an adapter written before it emits none, which a reader treats
  as `null`.
- `type` is the native issue-type name (the type axis, org-defined `Task`/`Bug`/
  `Feature`), or `null` when the item has none. On GitHub it is the native Issue Type
  (`create-item --type` sets it; requires push access, silently dropped otherwise);
  the `local-markdown` adapter has no native-type registry, so `--type` is stored and
  echoed verbatim (an offline-parity scalar). Additive field: items predating it read
  as `null`.
- `blocked_by_count` counts **open** blockers plus blockers **closed as won't-do**
  (not planned, or a duplicate): the work a won't-do blocker stood for will not be done,
  so its dependent must not graduate onto the frontier. Any other closed blocker is
  resolved. `blocked_by_wont_do_count` counts the won't-do blockers again; a non-zero
  value means the dependent waits on nothing that will finish and needs re-triage.
  Reading a close reason is optional per adapter, and an adapter that cannot read one
  keeps the closed-means-resolved count and reports `blocked_by_wont_do_count: 0`:

  | Adapter | Resolved | Won't-do (blocks, counted) |
  |---|---|---|
  | GitHub | `stateReason` `COMPLETED` or `null`, carrying no `wont_do_labels` label | `NOT_PLANNED`, `DUPLICATE`, or any close carrying a `wont_do_labels` label |
  | Linear | state type `completed`, while `done_state_types` lists it | other done types (`canceled`, `duplicate`) |
  | local-markdown | `closed`, no `state_reason` or `completed` | any other `state_reason` (`not_planned`, `duplicate`, ...) |
  | Jira | done-category blocker with no resolution, a resolution id in `resolutions.completed`, or any resolution when `resolutions` is absent | resolution id in `resolutions.wont_do` |
  | Gitea | any closed blocker (won't-do detection unsupported) | none |

  No adapter carries a built-in list of a consumer's won't-do markers: Jira resolutions
  and GitHub labels are named per tracker, so the team binding classifies them
  (`config.jira.resolutions`, `config.github.wont_do_labels`, both optional and
  written by `/work-items:setup`).

  GitHub: `blockedBy.totalCount` keeps counting closed blockers and the `gh --json
  blockedBy` projection has no `stateReason` or labels, so the adapter reads each closed
  blocker's `stateReason` and labels through `gh api graphql`. The optional team binding
  key `config.github.wont_do_labels` (an array of label names, no default, matched
  case-insensitively; a present value must be an array of non-empty strings, exit `3`)
  makes a closed blocker carrying any listed label won't-do whatever its `stateReason`,
  for repos that mark won't-do with a label; absent, only the reasons above count. When
  that query fails, or returns no node for a blocker, the closed blocker keeps blocking
  (fail closed) without counting as won't-do, and a warning goes to stderr. A `null`
  reason is an issue closed before GitHub recorded reasons. Jira reads done blockers'
  resolutions with one extra search and fails closed the same way ("jira adapter"
  below); it also keeps a done blocker blocking, without counting it as won't-do, when
  its resolution id is in neither list.
- `parent_id` is a fully-qualified ID or `null`. Bulk `list-items` rows MAY carry
  `parent_id: null` when the provider's list surface omits parent data (GitHub's does);
  `get-item` is authoritative for parent linkage.

Envelopes: `list-items`, `list-sub-items`, and `list-frontier` emit
`{"schema_version":"1.0","items":[…],"truncated":false}`. `truncated` is a boolean every
bundled adapter emits (see "Adapter contract"); `list-frontier` passes its source envelope's
flag through unchanged, so a frontier filtered from a truncated listing is truncated even when
its `items` is empty. An adapter written before the field emits none, and `list-frontier` then
emits none either: a reader treats an absent `truncated` as **unknown, never as complete**.

Per-verb result objects:

| Verb | Result fields (beyond `schema_version`) |
|---|---|
| `create-item` | normalized item object |
| `get-item` | normalized item object; with `--history`, plus `state_history: {available, events, reopen_count, reason}` ("Verbs") |
| `claim` | `id, holder, acquired_at, renewed_at, ttl_hours, lease_comment_id, session_id, native_status` (`native_status` is `"In progress"` when confirmed, else `null`) |
| `renew-lease` | same as `claim` (with bumped `renewed_at`) |
| `release` | `id, lease_comment_id, released` (bool), `reason` |
| `reclaim` | `id, reclaimed` (bool), `reason` |
| `link-blocks` | `id, blocked_by, linked: true` |
| `add-sub-item` | `id, parent_id, linked: true` |
| `list-sub-items` | `{items:[…]}` envelope of normalized item objects (each `parent_id` = the container) |
| `label-provenance` | `id, admitted` (bool), `labels: [{label, actor, at, permission, role, trusted, reason}]`, `body_edit: {edited_at, after_admission, reason}` (`null` where not read) |
| `get-statuses` | `statuses` (item id → option name or `null`) |
| `set-labels` | `id, added` (list), `removed` (list), `labels` (resulting list) |
| `set-native-status` | `id, status` (name or `null`), `available` (bool), `updated` (bool; plus `reason, fallback` on exit `6`) |
| `set-status` | `id, storage` (`field` or `labels`), `state`, `field` (`"Work status"` or `null`), `field_id`, `option_id`, `held` (bool), `label`, `removed_labels` |
| `status-storage` | `storage` (`field` or `labels`), `field` (`"Work status"` or `null`), `reason` |
| `add-recurrence` | `id, source_link, recorded` (bool, `false` when the link was already recorded), `reason` |
| `put-artifact` | `id, available` (bool), `action` (`"created"` \| `"updated"` \| `null`), `artifact: {number, name, type, url}` (or `null` with `reason, fallback` on exit `6`) |
| `list-artifacts` | `id, available` (bool), `artifacts: [{id, number, name, type, url, created_at, updated_at}]` (plus `reason, fallback` on exit `6`) |
| `get-artifact` | `id, available` (bool), `artifact: {id, number, name, type, url, version, body, created_at, updated_at[, versions]}` (or `null` with `reason, fallback` on exit `6`) |
| `link-relates` | `id, related_to, available` (bool), `linked: true, symmetric: true` (or `linked: false, reason, fallback` on exit `6`) |
| `unlink-relates` | `id, related_to, available` (bool), `linked: false, unlinked: true, symmetric: true` (or `reason, fallback` on exit `6`) |
| `list-relates` | `id, available` (bool), `items: [{id, title, state, url}]` (plus `reason, fallback` on exit `6`) |
| `wayfind-labels` | `prefix, prefix_source, human_gated, human_gated_source` (each source `binding` or `default`) |
| `capabilities` | manifest object (see below) |

## ID grammar

`<provider>:<owner>/<repo>#<number>`, e.g. `github:acme/webapp#1335`.
Fully qualified, opaque to core, parsed only by the adapter. Bare `#123` is never
persisted in any durable artifact.

## Exit codes

| Code | Meaning |
|---|---|
| `0` | ok |
| `1` | internal / unexpected |
| `2` | usage (bad args, unknown verb, malformed ID) |
| `3` | binding/config missing or invalid; missing prerequisite binary (first-run signal) |
| `4` | auth |
| `5` | not found |
| `6` | capability-unsupported (declared `false` in manifest) |
| `7` | conflict / precondition (claim race, provider ceiling hit) |
| `8` | provider unavailable (network, rate limit) |

This table covers only codes the **script itself** returns. A harness-level denial of the Bash
tool call that would have invoked the script (e.g. an auto-mode risk classifier refusing the
invocation before the process starts) produces no exit code at all: the script never runs.
Callers that branch on exit code (such as the reclaim loop in `skills/work/SKILL.md` "Step 0")
MUST treat that case separately from any code in this table, not coerce it into one.

## Lease protocol

Claim = **assignee (authenticated human user) + lease record**. The lease is a dedicated
issue comment with a machine marker. The GitHub adapter's `claim` has two modes:

- **Default:** the holder is the authenticated login (`gh api user`), and the claim assigns it
  (steps 1 to 5 below). Local sessions use this mode.
- **Lease-only (`--lease-only`):** the claim posts the lease comment and assigns no one. It skips
  steps 1 and 2, and on a lost arbitration it supersedes its own comment and touches no assignee.
  In either mode, a failure after the comment is posted and before the emit also supersedes it
  (and, in default mode, rolls back the assignment by the step 4 rule).
  `--holder <h>` names the holder instead of the authenticated login, for a caller whose token
  cannot read `GET /user` (a GitHub App installation token, which a CI job holds). The issue lane
  claims this way, holding `vars.AUTOMATION_LANES_APP_SENDER_ID`, before its model starts.
  The lane claims with `--session-id run-<run id>` and releases its lease when its report job
  ends. With `GITHUB_SERVER_URL` set, such a lease comment adds a readable Markdown link to that
  run below the marker; readers take the lease from the marker alone, and an in-place edit
  (renew, supersede) rewrites the marker without it. A lane run that ends before that (cancelled, timed out, or failed on a rate limit), or a
  release that fails, leaves its lease live, and the next claim treats it as released once the run
  has completed (claim step 4).

Arbitration is the same in both modes (step 4), so a local claim made while a lane lease is live
backs off, and a lane run that finds a live local lease backs off without starting its model.

```text
<!-- work-item-lease v1 {"schema_version":"1.0","holder":"<gh login>","acquired_at":"<ISO>","renewed_at":"<ISO>","ttl_hours":24,"session_id":"<opt>","phase":"<opt>"} -->
```

- Created at claim; **edited in place** at renew (`renewed_at` bump); superseded at
  reclaim, back-off, release, or a claim that finds its run completed (claim step 4) by adding
  `"superseded_at":"<ISO>"` to the JSON.
- A lease is **live** when it has no `superseded_at` and `renewed_at + ttl_hours×3600 +
  (ttl_minutes×60)` is in the future. `ttl_hours` defaults from binding
  `config.lease_ttl_hours`; `ttl_minutes` defaults to `0` and may be set per claim via
  `--ttl-minutes` or binding `config.lease_ttl_minutes`.
- A lease with `renewed_at` more than 300 s after now is not live.
- A lease whose TTL exceeds 168 h is not live, so the github and local-markdown `claim` refuse such a TTL (exit 2) before any write.
- The GitHub adapter counts a lease comment only from an `OWNER`, `MEMBER` or `COLLABORATOR`
  author, or from a bot (an App installed on the repository: the issue lane's `github-actions[bot]`
  or a `gh-bot.sh` App).
- `renew-lease` renews **only a live lease**. A lease that is still the active
  (non-superseded) lease but already **expired**, meaning `renewed_at + ttl_hours` elapsed with
  no back-off yet, is refused (exit `7`), never revived: a delayed holder must not undo a
  TTL-based handoff. Recovery from an expired lease is a fresh claim/reclaim, not a renew.
  The GitHub adapter's `renew-lease` also refuses (exit `7`) a live lease that an earlier live
  lease outranks under claim step 4; a newer live lease does not stop it, since that is a
  claimant that has not backed off yet, except within 300 s (the skew a lease reader tolerates)
  of the lease's expiry. There the newer claimant may already have found the lease expired and
  started, so the lease must also be the newest non-superseded one, else exit `7`. The Linear
  adapter's `renew-lease` applies the outranked refusal only. When the GitHub adapter's clock
  read after the PATCH is at or past the old expiry, the PATCH may have revived an expired lease,
  so it supersedes its own lease, runs claim step 4's hand-back for the lease's holder, and exits
  `7`, whatever the leases show. When that clock read is within the margin before the old
  expiry, it re-reads the leases (one retry on a failed read); a newer live lease there makes it supersede its own
  lease, run claim step 4's hand-back for the lease's holder on a fresh list (a superseded lease
  is beyond reclaim), and exit `7`, and a list it still cannot read keeps the renewed lease (exit
  `0`, with a warning). A clock read earlier than the margin adds no read. A PATCH that fails
  may still have landed (a timeout), so when the clock read after it is at or past the old
  expiry, or within the margin before it, the renew backs off the same way whatever the leases
  show; earlier than the margin it exits with the PATCH's error. Each back-off tries its
  supersede twice and runs the hand-back only after one succeeded: a lease it could not
  supersede may still be live, so the holder stays assigned, and the renew exits `7` either
  way. On exit `7` the session no longer holds the item, so it stops writing to it, and to
  continue it claims again, which backs off if another session holds it. That check has no
  compare-and-swap either: it covers a claimant that posted before the re-list, while a renew
  stalled between the re-list and its return stays open, and GitHub's read-after-write
  consistency for comments is assumed.
- `session_id` is optional and collision-prone; a missing/duplicate `session_id` still counts as a
  competing lease. The one shape the GitHub adapter's claim step 4 reads is `run-<id>`, a workflow run of the
  item's repository; any other value is diagnostic only.
- `phase` names the work the lease is for: `triage`, `discovery` or `implementation`. The github
  and local-markdown `claim` write it from `--phase <kind>` and refuse any other value (exit 2)
  before any write. A lease with no `phase` field is an implementation claim. `renew-lease`, and
  the github `reclaim`, keep the field, since they edit the lease JSON in place. It is metadata only:
  arbitration and liveness ignore it, so a triage lease blocks an implementation claim like any
  other live lease. The claim and renew result objects do not carry it; read it from the lease.
- The **lease handle** (`lease_comment_id`, emitted by `claim`/`renew-lease`) is
  provider-specific: the GitHub adapter uses the lease comment's own id (external,
  not stored in the JSON); the local-markdown adapter has no external ids, so it
  embeds a store-global `lease_comment_id` field in the marker JSON. `renew-lease` and
  `release` address a lease by this handle either way.

Claim sequence (race-safe, same-identity aware):

1. Assign the authenticated user (`--add-assignee "@me"`, always the session identity,
   never the bot).
2. Re-read assignees. Self missing → assign once more and re-read (a same-login release may
   have removed it), still missing → exit `4`. Any other login present → back off: exit `7`,
   removing self by the step 4 rule.
3. Post the lease comment; capture its comment ID (comment identity, not `session_id`,
   discriminates same-login sessions).
4. Re-read all lease comments. If an earlier live lease exists that is not our own
   comment, the foreign lease wins → supersede own comment, exit `7`. On that loss, on the
   step 2 back-off, and on any failure from step 1 until the emit, the GitHub adapter runs the
   **hand-back** after superseding its own lease. Each of its lease lists retries once before it
   counts as failed, and each attempt counts a lease live when it is live at a clock read taken
   just before the list or at one taken after it: a renew only moves an expiry later, so a
   renewing holder never looks expired at the earlier read, a holder whose clock runs up to the
   skew bound ahead and renews during the list is inside that bound at the later read, and a
   lease that expires during the list still counts as live, so its login stays for reclaim. It lists the leases (a failed list counts as empty) and stops if one shows a
   live lease of the login other than its own; else it reads the assignees and stops only if that
   read succeeds without the login; else it removes the login, re-lists the leases (stopping on a
   failed list), and assigns the login again if a live lease of it other than its own has
   appeared. After such a re-add it lists the leases once more and removes the login again if
   that list shows no such lease, so a re-add never outlives the lease that earned it (a failed
   list keeps the re-add). Release and renew hand back the same way after their
   own supersede; the hand-back always lists the leases itself, after the caller's own lease is
   dead. Known limit: with no compare-and-swap, three sessions of one login can leave a holder
   unassigned. A hand-back's last removal, after a re-add, can land after a third session claims
   and wins, so that winner holds a live lease with nobody assigned. The lease still excludes
   every other worker: `list-frontier` offers the item, and each later claimant posts a lease,
   loses and backs off until that lease ends. On a win,
   re-read assignees and assign self again if a same-login release removed it after step 2.
   The back-off message prints the winner's holder with control characters removed.
   GitHub adapter: an earlier live lease whose `session_id` is `run-<id>` costs one
   `GET /repos/{owner}/{repo}/actions/runs/{id}` read (the token needs `actions: read`). A run
   whose `status` is `completed`, whatever its conclusion, holds nothing, so its lease is
   superseded in place (best-effort, the same `superseded_at` edit as a back-off) and arbitration
   moves to the next live lease. A run in any other status, or a read that fails, keeps the lease
   winning. A lease with any other `session_id` costs no read.
5. Emit the claim object.

Release (early end of the caller's own lease): `release` supersedes a lease before its TTL
elapses, so a session that has finished with an item hands it back at once instead of blocking
every later claim, same-login ones included (claim step 4), until expiry. It acts only on a lease
that is all of: on the addressed item, held by the authenticated login (or the `--holder` value,
which, like `claim`'s, replaces the `gh api user` lookup and is asserted by the caller; the comment
edit still needs the token's write access), and, for a live lease, not outranked by an earlier
live lease under claim step 4 (the completed-run rule included); a newer live lease is a claimant
that has not backed off yet and does not stop the release. Anything else is refused with exit `7`:
a cross-item handle, another login's lease, a live handle an earlier live lease outranks, or an
expired handle under a newer non-superseded lease. The first two write nothing. An outranked live
handle backs off as `renew-lease`'s back-off does: it tries the supersede twice and runs the
hand-back below only after one succeeded, since a lease it could not supersede may still be live,
so the holder stays assigned and the message says so. An expired handle under a newer lease runs
the hand-back alone, since its lease no longer holds the item. The login check
exists because lease handles are public (a GitHub comment id), and within one login the handle
tells sessions apart, as for `renew-lease`. An already-superseded or expired lease is an
idempotent no-op (`released: false`, exit `0`), because it already blocks nobody; an
already-superseded lease takes this exit whoever holds it, and for another login's lease release
writes nothing. A live lease is superseded in place (`released: true`). On every exit `0` for a
lease the caller holds, release then runs claim step 4's hand-back for the holder, on a lease list
it reads after its own lease is dead (superseded by its PATCH, already superseded, or expired).
That removal includes an assignment of the same login a
person made by hand. Callers rely on it and clear no assignee
themselves; `/work-items:attend-queue` flips the role label, then releases. The write carries the same TOCTOU caveat as reclaim's
revalidation: GitHub's comment PATCH has no If-Match/CAS, so a concurrent writer can still
interleave. The verb is capability-gated (`verbs.release`); an adapter that declares it `false`,
or a manifest that predates it and has no key, exits `6`, and the caller falls back to waiting out
the TTL.

Reclaim (idempotent, run at session start, no scheduled sweep): when the latest lease is
expired, check activity (non-lease comments since `renewed_at`; open cross-referenced
PRs via the issue timeline). With activity, renew the lease in place, `reclaimed: false`.
With no activity, unassign **only the expired lease's `holder`** (a co-assignee added by a
human or a concurrent claimer is left in place, because removing it would strip a live claim and
leave the frontier treating the item as unassigned), supersede the lease, append an
explanatory comment, `reclaimed: true`. Ownership is **revalidated immediately before the
mutation**: the activity round-trips open a window in which a concurrent claimer can renew
or supersede the lease; if the active lease is no longer this one, or is now live, reclaim
intends a no-op (`reclaimed: false`). That revalidation is **intent, not a guarantee**: it
narrows the TOCTOU window but cannot close it: GitHub's issue-comment PATCH documents no
If-Match / CAS, so a concurrent writer can still win the race and a reclaim can still mutate
after a stale revalidation. Do not treat the check as CAS. A live lease is never the
*intended* reclaim target.
Branch-push activity signals are not implemented (deferred; comments + PR cross-references
carry the check). Long-running workers therefore **renew mid-flight** (`renew-lease` on the
claim's `lease_comment_id`) rather than relying on push activity (`/work-items:work` Step 5).

- **Clock skew.** Liveness compares provider timestamps (`renewed_at` in the marker) to the
  local clock (`date -u`). Assume the two are close enough for the configured TTL;
  sub-hour `ttl_minutes` make skew more visible.
- **ttl-0.** A claim with `ttl_hours: 0` and `ttl_minutes: 0` is born expired. Conformance
  relies on that; do not treat it as a live lease.
- **Comment-id monotonicity.** Same-login race arbitration treats an earlier numeric lease
  handle as the winner. GitHub lists issue comments by ascending ID by default; adapters
  MUST emit ordered unique numeric `lease_comment_id` handles.
- **Ambiguous lease post.** A lease comment POST that GitHub applies but reports as failed (a
  timeout) returns no comment id, so the claim cannot supersede it: that lease blocks the item
  for its TTL. The claim's rollback keeps the assignee for it when its lease list shows that
  lease. When its first list fails twice the rollback removes the assignee, and its re-list
  after the removal assigns it again if that list shows the lease (a re-list that fails twice
  keeps the removal).

## Containers and state

Two axes, one item model: a **container** is an ordinary item carrying the container
label (default `spec-container`; a spec container, the graph root of a decompose breakdown);
**state** is the
provider's native open/closed. Containers are never claimable by workers (no
`agent-ready`), so **a container is never its own frontier item**: `list-frontier` excludes
any item carrying the container label, unconditionally (global and `--parent`-scoped alike).
The container label resolves from the binding key `config.container_label`, a sibling of
`config.role_labels` (the marker names a graph root, not a worker role, so it is not a
role entry), trimmed, with the shipped default `spec-container` when the key is absent, null or empty
(`config.wayfind_label_prefix` loses only its leading whitespace); a whitespace-only value, or one with a control character, is a configuration error, as it is for
`config.wayfind_label_prefix` (resolution in `lib/binding.sh`, exported as
`WIT_CONTAINER_LABEL`; default defined once in `lib/labels.sh`). The remapped label must exist in
the consuming repo, and remapping a repo that already holds containers requires relabeling them: the frontier
exclusion matches the resolved string in any letter case, so items still carrying the old marker would
surface as frontier items. A `planning:wayfind` map is known by its wayfind-prefixed label, not
the container label ([`label-taxonomy.md`](../../reference/label-taxonomy.md#maps-and-containers) "Maps and containers"). Read
one container's children with
`list-sub-items <container>`; read the workable frontier within one container with
`list-frontier --parent <container>`. The frontier also excludes, unconditionally, any item
carrying a label that starts `wayfind:`: those are a wayfind map and its own items, which
`/planning:wayfind` drives, so a `--parent` frontier over a wayfind map holds only its
children without such a label. Aside from those exclusions the frontier is label-agnostic
and simply never surfaces items that are assigned or blocked.

### Multi-provider topology: the role-split model (recorded decision, not yet built)

A binding names **one** provider, and that provider is the **coordination surface**: the single
writable tracker where items are created, claimed, and closed. For consumers whose source of record
lives elsewhere the chosen shape is **one writable coordination provider, N read-only sources**,
expressed as an optional `sources: [...]` array of providers feeding reads only. A source's
read-only-ness keeps backlog pollution out structurally; whether a provider such as Jira can write
when it is the coordination provider is that adapter's section ("jira adapter").

**Nothing in the seam implements `sources`**: no adapter reads it, `lib/binding.sh` does not
resolve it, and the schema does not declare it, so a binding that sets `tracker.sources` is
rejected (exit `3`). A consumer who needs it opens a new item citing this section.

## Capabilities manifest

```json
{
  "schema_version": "1.0",
  "provider": "github",
  "verbs": { "create-item": true },
  "features": { "cross_repo_edges": true, "sub_items": true, "leases": true, "list_items_label_filter": true },
  "limits": { "sub_items_per_parent": 100, "sub_item_depth": 8, "dependencies_per_type": 50, "list_items_max": 1000 },
  "change_link": { "branch_pattern": "^[a-z]+/(routine-issue-)?([0-9]+)-" }
}
```

`change_link` is the branch grammar "Change links" defines. `features.list_items_label_filter`
and `features.state_history` are optional, and absent reads as `false` ("Adapter contract",
"Verbs").

Provider ceilings surface as exit `7` with the ceiling named on stderr when hit at
runtime (e.g. GitHub: 100 sub-issues/parent, 8 nesting levels, 50 dependencies/type).

Each `limits` value is a non-negative integer **or `null`**, and the three cases are
distinct:

| Value | Meaning |
|---|---|
| `n > 0` | the provider enforces this ceiling; hitting it is exit `7` with the ceiling named |
| `0` | the underlying capability is unsupported, so read it together with the `verbs`/`features` entry that says so |
| `null` | the capability is supported and the provider enforces **no** ceiling |

`null` exists because `0` cannot say "unbounded" without also reading as "none allowed",
and a caller branching on the number would then see a ceiling that does not exist. A
provider with no documented ceiling declares `null` rather than inventing a plausible
number (Gitea's issue dependencies are the worked case: it rejects only duplicate and
circular edges, and caps nothing).

### Contract-version handshake

Adapters resolve consumer-local first ("Adapter resolution"), so a consumer-owned,
shadowing, or generated adapter can legitimately be built against a different contract
revision than the engine dispatching to it. The dispatcher therefore performs a
**directional tolerant-reader handshake** before every dispatch: it compares the manifest's
declared `schema_version` to the core's contract version (`WIT_SCHEMA_VERSION`,
`lib/json.sh`). Skew behavior, both directions:

| Manifest vs core | Behavior |
|---|---|
| no valid `schema_version` (MAJOR.MINOR) | refuse: exit `3`, stderr says the manifest cannot handshake. Consumer/generated adapters MUST declare one |
| newer MAJOR | refuse: exit `3`, stderr names both versions: "update the `work-items` plugin" |
| older MAJOR | refuse: exit `3`, stderr names both versions: "update or regenerate the adapter" |
| same MAJOR, newer MINOR | proceed with a stderr notice: minors are additive, so the core (a tolerant reader) ignores fields it does not know; updating the plugin consumes them |
| same MAJOR, MINOR ≤ core | proceed silently: additive fields introduced after the adapter's revision are optional by definition, so an older adapter simply omits them |

Major skew is a **configuration error, not a degradation**: exit `3` is the same
first-run/setup signal as a missing binding, pointing at the mismatched pair rather than
failing later inside a verb with a shape error. The conformance suite asserts both refusal
directions and the newer-minor notice against a synthetic skewed manifest, and every real
conformance case exercises the passing handshake.

## Change links

The text that links a change (a pull request, a commit) to its work item, and the token a
branch name carries to name that item, are provider grammar: `Closes #42` on GitHub, `Closes
ENG-123` on Linear, an issue key on Jira. The adapter owns both, so a skill asks the bound
adapter instead of writing GitHub's grammar
([skills and agents review rules](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/review/skills-and-agents.md)).

`change-link` is offline: it never calls the provider and does not check that the item exists
(`get-item` does). It takes exactly one input form:

| Input | Meaning |
|---|---|
| `<id>` | a qualified item ID ("ID grammar") |
| `--branch-ref <ref>` | a token captured from a branch name; the adapter qualifies it into an ID, exit `5` when it names no item of this binding (wrong shape, or a Jira project or Linear team outside the declared scope); exit `2` stays a usage error |
| `--branch <name>` | core applies the manifest's `change_link.branch_pattern` to the name and dispatches `--branch-ref` with the last capture group; no match is exit `5` |

`--repo <o>/<r>` names the repository the change lives in. GitHub and Gitea need it to qualify a
`--branch-ref`; local-markdown, which has no forge, qualifies one in its default namespace and
ignores it. A manifest declaring `change-link` without `change_link.branch_pattern` makes
`--branch` exit `3`. GitHub and Gitea
emit the short `#N` form only when it equals the item's repository, else the cross-repository
`owner/repo#N` form, which both providers also honor inside the same repository.

```json
{ "schema_version": "1.0", "item_id": "github:acme/webapp#42", "closes": "Closes #42", "refs": "Refs: #42", "branch_ref": "42" }
```

- `closes`: the line that links the change and closes the item when the change merges into the
  default branch. `null` when the provider closes nothing on merge (jira, local-markdown): the
  caller then closes the item itself after the merge.
- `refs`: the line that links the change without closing the item.
- `branch_ref`: the token a branch name carries, as in `<type>/<branch_ref>-<slug>`.

The manifest declares the branch grammar as `change_link.branch_pattern`, a POSIX ERE whose
**last** capture group is the `branch_ref`. A consumer convention (for example
`/source-control:pull-request`'s `branch_issue_pattern`) may override it; the adapter's pattern is
the default. A manifest with `change-link` absent from `verbs` predates this section: the verb
exits `6` and the caller keeps its own default.

| Provider | `closes` | `refs` | `branch_ref` | `branch_pattern` |
|---|---|---|---|---|
| github | `Closes #N` | `Refs: #N` | `N` | `^[a-z]+/(routine-issue-)?([0-9]+)-` |
| gitea | `Closes #N` | `Refs: #N` | `N` | `^[a-z]+/(routine-issue-)?([0-9]+)-` |
| linear | `Closes ENG-N` | `Refs ENG-N` | `ENG-N` | `^([^/]+/)?([A-Za-z][A-Za-z0-9]*-[0-9]+)-` |
| jira | `null` | `Refs: SW2-N` | `SW2-N` | `^([^/]+/)?([A-Z][A-Z0-9_]*-[0-9]+)-` |
| local-markdown | `null` | `Refs: <id>` | `N` | `^[a-z]+/(routine-issue-)?([0-9]+)-` |

Sources, read 2026-10-11 (recheck when a provider renames its linking keywords): GitHub's closing
keywords ([Linking a pull request to an issue](https://docs.github.com/en/issues/tracking-your-work-with-issues/using-issues/linking-a-pull-request-to-an-issue));
Gitea's closing keywords and `owner/repository#N` form
([Automatically Linked References](https://docs.gitea.com/usage/automatically-linked-references));
Linear's closing and non-closing magic words ([GitHub integration](https://linear.app/docs/github));
Jira links a branch, commit or pull request by its capitalized key and documents no closing
keyword ([Reference work items in your development work](https://support.atlassian.com/jira-software-cloud/docs/reference-issues-in-your-development-work/)).
`Refs: #N` with the colon is the non-closing linkage line `/source-control:pull-request` accepts;
GitHub itself links any `#N` mention without closing it.

## Identity routing (GitHub adapter)

Tracker writes (item create, lease comments, reclaim notes) route through an optional bot wrapper
(`gh-bot.sh`) when a wrapper is found, and fall back to bare `gh` when neither location has one.
Resolution is consumer-local-first, plugin-bundled fallback, mirroring "Adapter resolution", anchored
at the same repo root (`${CLAUDE_PROJECT_DIR}`, else the git toplevel): the
adapter checks `<repo root>/tools/github-auth/gh-bot.sh` first, independent of where the
adapter itself resolved from (so a shadowed consumer-local adapter still finds the consumer's wrapper),
then falls back to `…/github-auth/gh-bot.sh` bundled beside the seam tree. A plugin install ships no
wrapper at either path, so writes use bare `gh` by default (plugin-lift portability); a repo that wants
bot-attributed writes provides the wrapper at its own project root, with zero vendoring. A default-mode
claim assigns the authenticated human user via bare `gh` (`@me` must resolve to the session identity,
not the bot); a lease-only claim assigns no one. Reads are bare `gh`.

## local-markdown adapter

The `local-markdown` adapter is the conformance reference implementation and a
degraded-offline surface. It is never a coordination surface. It touches no
network tool (`gh`, `curl`); the conformance suite runs it in CI, offline.

- **Storage.** One markdown file per item at `<storage_dir>/<number>.md`
  (`config.storage_dir`, required, with no baked default). Item numbers are a
  single-writer monotonic counter (max existing file number + 1). Frontmatter carries
  `id`/`title`/`state`/`assignees`/`labels`/`parent` as one-line JSON values
  (YAML-flow-compatible, robust to special characters). Dependency edges are
  structured `Blocked by: <id>` body lines; `blocked_by_count` counts blockers whose
  file exists and that are `open`, or `closed` with any non-empty `state_reason` other
  than `completed` (such as `not_planned` or `duplicate`); those closed ones also count
  in `blocked_by_wont_do_count`. A closed item with no `state_reason` was completed. An optional
  `closed_at` field (a UTC ISO-8601 timestamp string) holds when the item was closed, and
  `create-item`'s sibling check reads it (see "Verbs"). This adapter has no close verb (the seam
  has none, by design), so no verb writes `state` or `closed_at`: whoever closes an item by
  editing its file sets `state: "closed"` and, for the sibling check to count the close as
  recent, `closed_at`. A closed item without `closed_at` counts as closed more than 24 hours
  ago and never blocks a new create. The lease is the same inline marker used
  everywhere (see "Lease protocol"), appended to the item file.
- **Identity.** No authenticated provider user exists offline, so `claim` records the
  holder from `git config user.name` (falling back to `$USER`, then `local`) and
  writes it to `assignees`.
- **Single namespace.** `cross_repo_edges` is `false`: one store is one logical
  namespace (default owner/repo `local/markdown`, overridable via `--repo` at
  create). Items address by number, so a blocker in another namespace is a text
  pointer only, never a resolvable edge.
- **Degradation (declared, never silent).** The manifest declares `reclaim: false`:
  reclaim's contract requires an activity check over coordination-surface signals
  (non-lease comments since `renewed_at`, open cross-referenced PRs) that a flat file
  store does not have. Invoking `reclaim` on this provider exits `6` with a stderr
  message (the core gates on the manifest before dispatch). `release: false` is
  likewise declared for now: superseding the lease here would still leave the stored
  assignee, which this adapter's frontier projection clears only for an expired lease,
  so the verb needs that projection extended before it ships. The GitHub-only verbs
  (`label-provenance`, `set-fields`, `set-native-status`, `get-field-options`,
  `get-statuses`, the artifact verbs and the relates verbs) are declared `false` too;
  every other verb is supported. Because no reclaim clears an
  abandoned claim, `list-items` compensates offline: an item whose lease has expired
  is reported with an empty `assignees` (its effective post-expiry assignment), so
  the core frontier returns it to selection. `get-item` still reports the stored
  assignee, keeping the raw claim record inspectable.
- **Offline role activates only by manual binding switch**: the local-markdown
  provider is used when a repo's binding names it, never as an automatic fallback
  from a network failure of another provider.

### Branch, worktree, and lease confinement

The store is working-tree files (`<storage_dir>/<number>.md`). Visibility is
therefore confined to the tree that holds those files. Untracked or uncommitted
item files are **not** branch-isolated in the same worktree: `git switch`
normally carries them onto the new branch (and a nonconflicting uncommitted
lease edit can likewise follow). Invisibility holds for sibling worktrees that
do not share those store files, and for committed store files on other branches
until those commits are merged. `wit_next_number` is the max existing file
number + 1 with no file lock, so two diverged branches (or two writers against
one store) can both mint the same next number.

A relative `config.storage_dir` roots against the **binding file's directory**
(for a `<home>/work-items.yaml` binding under the repo root, the repo root itself),
not the caller's CWD (`lib/binding.sh`). Distinct worktrees that resolve the
same binding (e.g. via a shared `CLAUDE_PROJECT_DIR`, since anchored discovery gives
each worktree its own git-toplevel binding otherwise) therefore share one store
when `storage_dir` is relative. Distinct
worktrees that each carry their own copy of the binding and store, the
`/work-items:work` skill's worker-worktree model, each have a divergent copy:
an uncommitted lease is invisible to a sibling worktree; a committed lease is a
lease-churn commit on that worktree's branch. A shared **absolute**
`storage_dir` across worktrees is one store, so concurrent create/claim races
on numbers and the lease marker.

Claim identity is `git config user.name`, then `$USER`, then `local`. The same
git user in two worktrees looks like the same holder. The lease handle is a
store-global `lease_comment_id` in the marker JSON (not a GitHub comment id).
The manifest declares `reclaim: false`; invoking `reclaim` exits `6`. On
expiry, `list-items` reports empty `assignees` (effective post-expiry
assignment) while `get-item` still shows the stored assignee.

This confinement is why multi-session / multi-machine work needs a
tracker-published spec on a coordination provider, a spec container lane
(see "Containers and state"). local-markdown is never that surface.

## jira adapter

The `jira` adapter binds a Jira Cloud project set behind the seam. It is **read/resolve-only
by default**: `get-item`, `list-items`, `change-link`, and `capabilities` are
supported; `create-item`, `claim`, `renew-lease`, `release`, `reclaim`, `link-blocks`, `add-sub-item`,
and `list-sub-items` are declared `false` in the manifest and exit `6` at the core capability
gate: **no code path creates, claims, or mutates a Jira ticket by default.** Consequently
`/work-items:work`, `track start`, and `list-frontier --parent` (which needs `list-sub-items`)
cannot operate on a Jira binding until writes are explicitly enabled, an accepted gap; the
opt-in-write mechanism is a sequenced follow-up. Branch/PR `SW2-*` linkage runs through
`change-link` ("Change links").

- **API.** Jira Cloud REST v3 over HTTPS via `curl`. Reads use `GET /rest/api/3/issue/{key}`
  and enhanced JQL search `POST /rest/api/3/search/jql` (token pagination via `nextPageToken`
  up to `limits.list_items_max`). ID grammar: `jira:<site>/<PROJECTKEY>#<number>` maps to the
  native key `PROJECTKEY-number` (e.g. `jira:acme.atlassian.net/SW2#12345` ⇄ `SW2-12345`);
  `owner` is the Cloud host, `repo` the project key, `number` the issue number.
- **Auth.** Basic auth: Atlassian account email + API token (passwords are deprecated). The
  token is read from the env var **named** by `config.jira.auth_env` (never stored in the
  tracked binding) and passed to curl via a stdin config (`-K -`) so it never appears in argv.
  Missing/empty token env var → exit `4`. `auth_env` must be a valid shell identifier
  (`[A-Za-z_][A-Za-z0-9_]*`), validated at config load (exit `3`) since it is dereferenced.
  Tokens expire (lifetime read at
  [manage API tokens for your Atlassian account](https://support.atlassian.com/atlassian-account/docs/manage-api-tokens-for-your-atlassian-account/)),
  so the adapter treats rotation as a normal lifecycle event (a clear exit-`4` surface, re-bind in
  setup).
- **Credential-egress guard.** `site` is the host the Basic-auth token is sent to, and the
  binding is tracked (PR-modifiable). It is validated at config load (exit `3`) to be a **bare
  hostname**, with no scheme, path, `@` userinfo, port, or control characters, so a binding cannot
  smuggle URL structure that redirects the credential, and to be an Atlassian Cloud host
  (`*.atlassian.net`) **unless** the binding sets `config.jira.allow_custom_domain: true` to
  explicitly accept a custom-domain tenant (deny-by-default on credential egress).
- **Binding config.** Jira has no `gh repo view` equivalent to derive scope at runtime, so
  `config.jira` is required (a binding missing `site`, non-empty `project_keys[]`, `auth_email`,
  or `auth_env` → exit `3`):

  ```json
  {
    "schema_version": "1.0",
    "provider": "jira",
    "config": {
      "lease_ttl_hours": 24,
      "jira": {
        "site": "company.atlassian.net",
        "project_keys": ["SW2", "ABC"],
        "auth_email": "ci@company.com",
        "auth_env": "JIRA_API_TOKEN",
        "blocked_by_link_type": "Blocks",
        "done_category_keys": ["done", "completed"],
        "resolutions": { "completed": ["10000"], "wont_do": ["10001", "10002"] }
      }
    }
  }
  ```

  `list-items`/`list-frontier` build JQL scope from `project_keys`, and `--label` adds a
  `labels = "<name>"` clause, refusing (exit `2`) a label with a quote or a backslash rather
  than escaping it, and answering a label with whitespace, which no Jira label can hold, with an
  empty, complete listing; `--repo <site>/<PROJECTKEY>`
  narrows to one project (site must match the bound site, and the project must be one of the
  declared `project_keys`). `project_keys` is both the read scope and the authorization
  boundary: **every read is confined to the declared projects.** `get-item` refuses an id whose
  project is not in `project_keys`, and `--repo` may only narrow within them, never widen to an
  undeclared project the token can otherwise see (exit `2` on an out-of-scope project).
  `blocked_by_link_type` (default
  `"Blocks"`; when overridden it must be a non-empty string, because an empty/non-string value matches
  no issuelink and would silently zero `blocked_by_count`, exit `3`) and `done_category_keys`
  (default `["done","completed"]`; a present value must be a non-empty array, exit `3`) are the
  override keys
  for two facts deferred to a live-instance pass: the authoritative blocker link type and the
  exact `statusCategory` key for the "Done" category (the official spec's own example disagrees
  with real instances, and both known keys are defaulted so the adapter is independent of that
  deferred fact). `resolutions` classifies the instance's resolutions by **id**:
  `completed` lists the ids that resolve a done blocker, `wont_do` the ids that make it
  won't-do. It has no default and is team-binding only: absent, won't-do detection is off,
  no resolution lookup is made, and every done blocker is resolved. A present value must
  be an object with exactly those two keys, each an array of non-empty string ids, with no
  id in both (exit `3` otherwise). Ids, not names, because Jira admins can rename, add,
  and delete resolutions
  ([add, edit, or delete resolutions](https://support.atlassian.com/jira-cloud-administration/docs/add-edit-or-delete-resolutions/)), so no
  name list fits every instance and a rename must not reclassify a resolution.
  `/work-items:setup apply` writes the key from the instance's own resolution list.
- **Read-path normalization** (CONTRACT.md "JSON output contract"): `state` is `closed` when the
  `statusCategory` key is in `done_category_keys`, else `open`; `assignees` is the single `assignee`'s
  `accountId` as a one-element array (empty when unassigned); `labels` is Jira `labels[]`
  verbatim (canonical role labels ride as ordinary labels; `list-frontier --autonomous` filters
  them core-side); `type` is the issue-type name; `blocked_by_count` counts **open** inward
  `blocked_by_link_type` links (the linked issue's status is inlined in `issuelinks`) plus
  done ones that are not resolved, and `blocked_by_wont_do_count` counts the done ones whose
  resolution id is in `resolutions.wont_do`. `issuelinks` carries no resolution, so when
  `resolutions` is present the adapter reads every done blocker's resolution (`id` and
  `name`) in one `POST /search/jql` per page, or per issue for `get-item` (`key in (...)`,
  `fields: ["resolution"]`, up to 100 keys per query), skipped when there is no done
  blocker. Only blockers in `project_keys` are looked up; a done blocker in another project
  stays resolved. A done blocker with no resolution, or a resolution id in `completed`, is
  resolved. One whose id is in neither list (a resolution added after setup) keeps
  blocking (fail closed), is not counted as won't-do, and a stderr warning names the
  resolution and its id. When a lookup query fails, every blocker in that query keeps
  blocking without counting as won't-do: Jira answers a `key in (...)` naming one key it
  cannot resolve (a deleted issue, say) with a `400` for the whole query, so one bad key
  fails its whole chunk of up to 100 closed, with no retry. A blocker the search did not
  return keeps blocking the same way. Both warn on stderr, and the second names the
  missing keys; `parent_id` comes from
  `fields.parent` (subtask→parent universally, story→epic where the instance uses the unified
  parent field rather than the legacy Epic-Link custom field, a documented best-effort
  limitation deferred with the sub-item link-type question); `url` is `https://<site>/browse/<KEY>`.
- **Never a bot surface.** Reads carry the token owner's identity; project Browse permission
  governs visibility. There is no lease/claim machinery (writes are off), so `features.leases`
  and `features.sub_items` are `false`.

## linear adapter

Linear, over its single GraphQL endpoint (`https://api.linear.app/graphql`): reads, writes,
the claim/renew/reclaim lease protocol, native sub-items, dependency edges and `change-link`.
Its manifest declares `release` `false` until its provider mapping is written, and declares
`add-recurrence`, `label-provenance`, `set-fields`, `set-native-status`, `get-field-options`,
`get-statuses`, the artifact verbs and the relates verbs `false`. Auth is a **personal API key** sent as the bare
`Authorization` value (no scheme word), the headless-appropriate credential, since OAuth
needs an interactive grant no cloud agent can complete. Host is pinned to `.linear.app`.

Binding subtree `config.linear`: `host`, `scopes[]` (non-empty, each
`<workspace>/<TEAMKEY>`), `auth_env`. Optional: `done_state_types`, `page_size`,
`host_suffix`, `allow_custom_domain`. All scope entries must share one workspace, since an API
key reaches exactly one.

**Its one documented deviation from the lease protocol.** The contract's step 2 detects a
race by re-reading the assignees; that depends on GitHub's assignee **list**, where both
racers' assignments coexist. Linear's `Issue.assignee` is a **single field**: the second
writer overwrites the first and then re-reads only itself, so a step-2 check would report
"no race" to both racers. Arbitration therefore rests on the lease **comment ordering**
(the contract's own same-login tiebreak, promoted to primary here). Since Linear comment
ids are unordered UUIDs, the adapter mints its `lease_comment_id` from the comment's
`createdAt` in epoch milliseconds, the local-markdown precedent for a provider without
usable external ids, and breaks same-millisecond ties on the comment UUID so the ordering
stays total.

Other divergences, each verified against Linear's published GraphQL schema: a GraphQL
error arrives with **HTTP 200**, so the transport inspects `errors` before any caller sees
`data`; state is classified on `WorkflowState.type` (stable) and never on `.name`
(renameable per team); `inverseRelations`, not `relations`, is the blocked-by direction;
`create-item` takes label **IDs**, resolved from names against the team's label set; and
the seam id is `team-key + number`, never the UUID.

Offline coverage is the adapter's own `*.test.sh` with a mocked transport
(`WIT_LINEAR_CURL`), including the race, the same-millisecond tiebreak decided from both
sides, and reclaim's revalidation window. A live conformance pass is **deferred and
recorded**: no Linear workspace was reachable when it was built, and no test has run two
genuinely concurrent sessions.

## gitea adapter

Gitea / Forgejo, self-hosted, over the `/api/v1` REST surface. The first adapter produced by
`/work-items:onboard-adapter` rather than hand-written; its security skeleton is the generator's
template, so it carries the same guards as the `jira` adapter by construction.

Binding subtree `config.gitea`: `host` (bare hostname), `scopes[]` (non-empty, each `owner/repo`,
the declared read scope **and** the authorization boundary), `auth_env` (the env-var name
holding the API token, never the token). Optional: `page_size` (default 50), `host_suffix` (the
consumer's own egress pin: Gitea is self-hosted, so there is no vendor domain to pin against by
default), `allow_custom_domain`.

Supported: `create-item`, `get-item`, `link-blocks`, `list-items`, `change-link`, `capabilities`.
Every other manifest verb is declared `false` in `seeds/gitea/capabilities.json` and exits `6` at
the capability gate, including the four lease verbs and both sub-item verbs. Gitea's issue has no
parent link, so `sub_items` is structurally false; leases are declared false because whether
concurrent assignment is arbitrated cannot be settled without a live instance, and an emulated
lease over last-write-wins loses races silently.

Provider divergences that shaped it, each verified against the Gitea source rather than assumed
from GitHub's API, and all documented in `seeds/gitea/README.md`:

- A pull request **is** an issue (`pull_request` populated); `list-items` drops them.
- `create-item` takes label **IDs**, not names; the adapter resolves names first and refuses an
  unknown one rather than dropping it.
- `blocked_by_count` costs one extra request per item: the issue carries no dependency data and
  there is no bulk endpoint.
- A closed issue records no close reason, so a closed blocker is resolved and won't-do
  detection is unsupported (`blocked_by_wont_do_count` is `0`).
- `POST /issues/{index}/dependencies` makes the **URL** issue depend on the **body** issue; the
  sibling `/blocks` endpoint is the same edge inverted.
- `limits.dependencies_per_type` is `null`: Gitea rejects only duplicate and circular edges and
  enforces no ceiling.

Offline coverage is the adapter's own `*.test.sh` with a mocked transport (`WIT_GITEA_CURL`),
including a manifest-versus-filesystem check. A live conformance pass is **deferred and
recorded**: no Gitea or Forgejo instance was reachable when it was built; the binding at
`conformance/bindings/gitea.sh` is ready and refuses to run without an explicitly named
throwaway target.

## Conformance

`conformance/run-conformance.sh --binding <name>` runs the same abstract suite over any
adapter through the core CLI only: every verb, valid + invalid input, exit-code +
`schema_version` + JSON-shape assertions, claim-race back-off, CR-free stdout,
capability-gated skips (declared-unsupported verbs asserted to exit `6`), and the list
contract: `list-items` rows carry `created_at` as a UTC timestamp or `null` and `milestone` as a
name or `null`, `--label` with a label no item carries returns no items, and `get-item --history`
on a new item reports no events where `features.state_history` is declared and `available: false`
with a reason where it is not. Bindings live
at `conformance/bindings/<name>.sh` and provide setup (clean-at-start), target context,
and teardown.

Bindings resolve the **same two-root way adapters do** ("Adapter resolution"), first match
wins: `WIT_CONFORMANCE_BINDINGS_DIR` (a single explicit bindings root with no search, the
sibling of `WIT_ADAPTERS_DIR`), then consumer-local
`<repo root>/tools/work-item-tracker/conformance/bindings/<name>.sh`, then this copy's
bundled `bindings/`. A consumer-local or generated adapter lands in the consuming repo, and
the plugin directory is read-only and replaced on plugin update, so without the
consumer-local leg such an adapter could never be conformance-verified in place. `<name>` is
constrained to `^[a-z][a-z0-9-]*$` before it is interpolated into a path, so a traversing
name cannot escape the searched roots.

The GitHub binding targets a throwaway sandbox repo and is on-demand; it is
never pointed at a coordination repo. The `local-markdown` and `jira` bindings run offline
in CI: local-markdown against a temp store, and jira because its consume-only manifest means
every suite-exercised path is pre-network (capabilities cats the manifest, write verbs +
`list-sub-items` exit `6` at the gate, and no read verb is seeded since `create-item` is
`false`). Both are additionally re-run under a `gh`/`curl`-blocking PATH shim to prove they
touch no network tool. The jira read verbs are covered offline by the adapter's own
`*.test.sh` with a mocked curl; a live-Jira conformance pass is deferred to the work-laptop
pass that settles the exact `statusCategory` "done" key and blocker link type.

The dispatcher never resolves a seed from the plugin ("Adapter resolution"), so a conformance
run against the `jira`, `gitea` or `linear` seed itself sets `WIT_ADAPTERS_DIR` to `seeds/`, as
`bindings/jira.test.sh` does; with it unset, the run covers the consuming repo's copy.

The `gitea` and `linear` bindings are **on-demand like GitHub's**, not offline like jira's:
both manifests declare `create-item` true, so the suite seeds a real item and every case after
it is a live call. Each requires its own `WIT_CONFORMANCE_<PROVIDER>_HOST` and
`WIT_CONFORMANCE_<PROVIDER>_SCOPE` and refuses to run without both, so a destructive suite can
never fall back to a default target. Their `bindings/<provider>.test.sh` files therefore assert
the binding's shape and those refusals rather than running the suite; both live passes are
recorded as deferred in the adapter sections above.
