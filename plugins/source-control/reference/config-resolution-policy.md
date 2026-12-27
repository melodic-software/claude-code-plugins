# Convention config resolution: policy, layers, and semantics

## Contents

- [Loop-lane keys (`babysit_loop_*`)](#loop-lane-keys-babysit_loop_)
- [babysit-prs repository-policy keys](#babysit-prs-repository-policy-keys)
- [Trust and cost settings](#trust-and-cost-settings)
- [The layers](#the-layers)
- [Merge semantics: per-key override](#merge-semantics-per-key-override)
- [Drafting vs enforcement](#drafting-vs-enforcement)
- [Consumer `.gitignore`](#consumer-gitignore)
- [Failure modes](#failure-modes)

Companion to [config-resolution.md](config-resolution.md), which owns the config files, YAML keys, and review-bot triage rubric.

## Loop-lane keys (`babysit_loop_*`)

The same surface carries the repo-scoped configuration for the `/source-control:babysit-loop` lane:
which stop shape, autonomy tier, and per-dimension overrides a repository's merge lane runs under.
These are repository policy, not personal scalars: whether a repo drains or stands, and how much
merge authority its lane holds, are properties of the target repository, which the plugin's
user-settings-scoped `babysit_*` `userConfig` keys cannot express. Both surfaces coexist:
`userConfig` keeps the personal and machine scalars the babysit-prs mechanic documents (watched
owners, self logins, engine thresholds); this surface holds the lane policy a team reviews and
tracks. Because `pluginConfigs` is read from user settings, each `babysit_*` `userConfig` key has one
value per machine: an operator with several identity domains leaves those keys unset or launches the
lane with a per-domain `--settings` file. The table under
[babysit-prs repository-policy keys](#babysit-prs-repository-policy-keys) lists the keys a repository
sets; why the identity and trust keys stay in `userConfig` is in
[0039-keep-babysit-identity-keys-in-userconfig-and-move-repository-keys-to-the-cascade.md](https://raw.githubusercontent.com/melodic-software/claude-code-plugins/main/docs/adr/0039-keep-babysit-identity-keys-in-userconfig-and-move-repository-keys-to-the-cascade.md). Loop keys carry the `babysit_loop_` prefix so the two key
families sharing one file stay distinguishable.

In the personal YAML a loop key is a YAML key, exactly like the convention keys above. Every value
is a scalar except `babysit_loop_trusted_internal_bot_logins`, a closed list like
`pr_body_required_sections` (a YAML sequence), so the per-key override semantics below apply
unchanged (a closed list is taken whole from its one binding layer, never unioned).

**The team layer of every loop key is the YAML.** Each key in the table below takes its team value
from `docs/conventions/source-control.yaml`, validated by
[`schemas/source-control.schema.json`](../schemas/source-control.schema.json); a YAML the shared
reader rejects stops the lookup instead of falling back. Any `babysit_loop_*` key in it is
tracked adoption (below). Two readers apply this order:

- The local checkout, when it is the target repository: `lib/convention-key.sh layer <root> <key>`
  names the layer (`yaml`, `org`, or `none`) and `value` prints the team YAML value or falls back
  per key to `docs/conventions/source-control.org.yaml` in `standards_repository`. A file
  counts only when git tracks it (`git ls-files --error-unmatch <path>`), and a value outside the
  table below is reported and makes the team layer unreadable, as on the remote path.
- The target repository's default branch, through the contents API with no `ref`:
  `skills/babysit-prs/scripts/babysit_repo_config.py loop-keys <owner/repo>` prints the four values
  as JSON, each with the layer that supplied it (`config/source-control.yaml`,
  `docs/conventions/source-control.yaml`, `<standards_repository>:docs/conventions/source-control.org.yaml`,
  or `default`), and whether the target repository's own tracked YAML carries any `babysit_loop_*`
  key (`adopted`). Org inheritance applies only to non-merge loop defaults (`babysit_loop_stop_mode`,
  `babysit_loop_tier`, `babysit_loop_grace_window_minutes`); `babysit_loop_merge` and `adopted`
  remain bound exclusively to the target repository's tracked YAML so the org layer never raises
  merge authority. It reads no
  working tree. It exits 1 when the YAML cannot be fetched, is rejected, names one of the four keys
  without a scalar value, or holds a value outside the table below. The lane then treats the team
  layer as unreadable, which keeps merges `human-only`. The other nine keys have no script reader:
  the lane makes the same read and applies the same stops.

The merge gate (`babysit_merge.py --unattended`) reads `babysit_loop_merge` from the team YAML at
the pull request's base SHA. Its value sets the rung by itself, and a YAML that sets none leaves the
rung off. A YAML the gate cannot read or trust turns the rung off: one the shared reader rejects, or
whose value is empty, non-scalar or unknown.

| Key | Value | Default when absent |
|---|---|---|
| `babysit_loop_stop_mode` | `standing` or `drain` | `standing` |
| `babysit_loop_tier` | a `/source-control:babysit-prs` tier name (`safe`, `worker`, `autopilot`), the named preset over the autonomy dimensions | `safe` |
| `babysit_loop_discovery_scope` | tier name, overriding dimension 1 (which PRs enter the queue) out of the preset | preset value |
| `babysit_loop_fixing` | tier name for dimension 2 (branch-owned CI/review fix authority) | preset value |
| `babysit_loop_thread_resolution` | tier name for dimension 3 (review-thread resolution) | preset value |
| `babysit_loop_draft_elevation` | tier name for dimension 4 (draft handling / ready-marking) | preset value |
| `babysit_loop_barrier_overrides` | tier name for dimension 5 (blocker handling: escalate vs attempt-with-research) | preset value |
| `babysit_loop_merge` | an autonomy-ladder rung for dimension 6 (merge authority), ordered `human-only` < `c2-mechanical` < `c3-autonomous` < `full-autonomy` | `human-only` with no tracked adoption; `c2-mechanical` (the loop-lane convention's baseline) once the team-tracked layer carries loop-lane keys. See baseline activation below |
| `babysit_loop_escalation` | tier name for dimension 7 (escalation posture); the escalation *surface* is fixed by the loop-lane convention, never by config | preset value |
| `babysit_loop_grace_window_minutes` | positive integer, the concurrency-safety activity grace window | `30` |
| `babysit_loop_cycle_budget` | positive integer, cycles per session before the budget-hit stop | none, meaning no per-session budget |
| `babysit_loop_no_progress_threshold` | positive integer, consecutive no-progress cycles (open PRs in view, none merged, materially changed, or escalated; cycles held by the rate-limits floor are not counted) before the lane raises its stall escalation; it escalates and keeps looping, never stops | `3` |
| `babysit_loop_trusted_internal_bot_logins` | a YAML sequence of exact GitHub App bot logins the repository attests as its own internal automation, the C5 trust test's reviewed internal-bot trust signal; **honored in the team-tracked layer only** ("the C5 trust test's one reviewed widening" below) | none, the empty set: the trust test accepts `OWNER`/`MEMBER` only |

No key, `babysit_loop_merge` included, sets an approval count: how many approving reviews a merge needs comes from the repository
ruleset's `required_approving_review_count`, which the merge gate reads, and a repository with two
or more human reviewers sets it to at least 1.

Dimension semantics (what each tier value grants per dimension) are owned by the babysit-prs
autonomy table (`/source-control:babysit-prs`, "Autonomy tiers (per action class)"). The merge
dimension's rung semantics are owned by the loop-lane convention's autonomy
ladder ([`lib/references/loop-lane/README.md`](https://raw.githubusercontent.com/melodic-software/claude-code-plugins/main/lib/references/loop-lane/README.md),
`topology-autonomy-ladder-policy.md` and `topology-autonomy-ladder-exceptions.md` in the marketplace repository).

**Precedence: invocation arguments win, except for the two policy-floor keys.** For every loop key
above but `babysit_loop_merge` and `babysit_loop_trusted_internal_bot_logins`, an invocation
argument overrides both layers, as an explicit skill argument outranks stored config everywhere
in this plugin. `babysit_loop_trusted_internal_bot_logins` is the stricter of the two: it binds from
the target repository's team-tracked layer **only**. An invocation argument or any other layer
supplying it, in any direction, is ignored and reported, never merged, never honored (its own
section below owns the full rule). `babysit_loop_merge` is the other policy-floor key on this
surface (the consumer-config layering convention's sanctioned policy-floor class, declared here next
to its key): **raises bind from the team-tracked layer only**. Every increase in *standing* merge
authority is a reviewable, versioned config change, per the loop-lane convention's "Merge-rung
raises come only from the tracked config" rule. The personal override and an invocation argument may
each select a *lower* (safer) rung than the effective team-tracked value, never a higher one; a
raise supplied by any of them is ignored and reported.

**The one named exception: the typed pair `autopilot` + `--merge c3-this-run`.** Per the loop-lane
convention's "one named, explicit paired-argument exception" (`topology-autonomy-ladder-policy.md` and `topology-autonomy-ladder-exceptions.md`), an invocation whose own argument
line types both the literal `autopilot` tier keyword and the explicit raise argument
`--merge c3-this-run` widens *that single invocation's* merge dimension to the C3 rung, still
bounded by the C5 hold (below). Either token alone does nothing to the
merge dimension: `autopilot` is a merge-inert tier keyword, so a saved invocation or template
carrying it acquires no merge authority, and `c3-this-run` without the typed `autopilot` tier is
reported and ignored. The pair is not a config value and is never persisted: the next invocation
that does not type it reverts to whatever `babysit_loop_merge` resolves to through the normal
precedence above. It requires baseline adoption (next paragraph) like every other rung.

**The exception lifts the raise restriction only. A safer argument still wins, and is mutually
exclusive with the raise by grammar.** The sentence above ("an invocation argument may each select
a *lower* (safer) rung … never a higher one") keeps its lower half intact for every `--merge` value
other than `c3-this-run`, so `autopilot --merge human-only` merges nothing. The order is tracked
rung → the paired raise → the C5 hold below.

**No config layer or key ever supplies the exception's tokens.** The exception reads the literal
tokens on the invocation line and nothing else: `babysit_loop_tier: autopilot` in any of the three
layers resolves the *tier* (dimensions 1-5 and 7) without widening the merge dimension, the tier
default never supplies it, `c3-this-run` is not a rung name and is invalid as a
`babysit_loop_merge` value in any layer (reported and ignored there, never honored), and
`babysit_default_tier`, the `userConfig` scalar governing a bare `/source-control:babysit-prs`
invocation's tier, is not a loop-lane key and never supplies this lane's tier. If either token is
missing from this invocation's own argument line, the merge dimension resolves through the normal
precedence above with no widening. The raise token is never composed on the caller's behalf: a
model-routed launch of the lane runs without it or asks the operator, so a drain or merge phrasing
never becomes a merge-authority raise by inference.

**Baseline activation is tracked adoption.** The convention's baseline rung, human merge for
everything except gate-proven C2-mechanical PRs, is what a repository gets by *adopting* the lane,
and adoption must be a recorded change: no lane ever auto-merges without a reviewed change having
enabled it (loop-lane convention, "Autonomy ladder (merge authority)"). While the target
repository's tracked `docs/conventions/source-control.yaml` carries no `babysit_loop_*` key, the
merge dimension resolves to `human-only`, and the explicit-`autopilot` exception above does not apply either: it requires the
same adoption every other rung does. Landing loop-lane keys in that tracked file, a reviewable PR
in the target repository, is the recorded, human-ratified lane-enabling act, after which an absent
merge key defaults to the `c2-mechanical` baseline. A merge-capable tier supplied by an invocation
keyword or any other layer never substitutes for tracked adoption: with the tier merge-capable but
no tracked adoption, merges stay `human-only` and the lane reports why.

**Promotion-evidence gate.** A tracked rung is a ceiling, not autonomous-merge permission:
before the rung partition admits any PR, the lane resolves the cells the effective rung needs
(`C2-auto-merge` at `c2-mechanical`, every promotable cell at the C3 rungs) through the trusted
promotion-evidence gate, fail-closing to unpromoted when evidence is unavailable or unqualified
(`${CLAUDE_PLUGIN_ROOT}/skills/babysit-loop/reference/promotion-evidence-resolution.md`).
No work class is read. Until that gate returns a qualified read, no PR enters the merge-eligible
set regardless of `babysit_loop_merge`; operators keep `--merge human-only` on launch lines.

**C5 hold.** Untrusted provenance is the one work class that holds a merge: no rung, no config
key, and no invocation argument, including the explicit-`autopilot` exception above, grants merge
authority over a `provenance: untrusted` (C5) pull request. It is not a
`babysit_loop_merge` value but a hold the resolved rung always composes under. The unattended merge
gate enforces it in code (`trust_refusal` in `babysit_merge_policy.py`: a linked issue carrying a
label naming untrusted work, or one a non-human removed) and refuses a fork head; the loop's rung
partition derives C5 from the pull request, not the class stamped on the item it closes, because
provenance "dominates every other property" (`work-classes.md`, `C5`): a cross-repository head, or
a failed trust test (`authorAssociation` other than `OWNER`/`MEMBER` and no
`babysit_loop_trusted_internal_bot_logins` match, per the trust-signal section below), each failing
closed to C5 when its field is unavailable. No other class holds or admits a PR: the partition
reads no `work-class:` label and compares no class to the rung, and a diff that cannot be read
fails closed. **Never derive C5 by testing the PR author's login against
`babysit_watched_owners`.** That key is a repository-owner allowlist, not a trusted-author list, so on an organization-owned
repository it would classify every internally authored PR as C5.

**`babysit_loop_trusted_internal_bot_logins`: the C5 trust test's one reviewed widening,
team-tracked layer only.** Repository-owned GitHub App bot identities are never organization
`MEMBER` accounts (a Dependabot PR reports `CONTRIBUTOR`), so with no further signal the C5 trust
test classifies the org's own automation as untrusted provenance, though `work-classes.md` places
org-owned automation's mechanical output in C2. This key is the recorded trust signal reconciling
the two, and every rule below is fail-closed:

- **Value grammar.** A YAML sequence in the team YAML, one
  exact GitHub App bot login per item (e.g. `- my-lane-bot[bot]`), the same closed-list grammar as
  `pr_body_required_sections`, taken whole from the binding layer. Matching is exact and ASCII case-insensitive (GitHub logins are
  case-insensitive); no globs, prefixes, aliases, or suffix inference.
- **Team-tracked layer only, target repository, default branch, always.** The key is honored **only** in the team-tracked layer, and that layer is
  the TARGET repository's tracked `docs/conventions/source-control.yaml`, read from its **default branch** (`gh api` contents), on every
  resolution, even when the current checkout is that repository.
  This is stricter than the merge rung's checkout-aware read: a working-tree read follows the
  checkout's current branch, and a checkout on a bot-authored branch would let the very PR under
  classification supply its own trust grant. Never read this key from any working tree. A trust
  grant is a recorded, reviewable, versioned config change, like every other trust grant on this
  surface; an appearance in the personal override or an invocation argument is
  ignored and reported (see the precedence exception above), and a PR branch editing the tracked
  file can never self-grant, because resolution reads no branch but the default.
- **Unset is the empty set.** Absent, unreadable, or malformed → no trusted internal bots → the
  trust test is exactly the `OWNER`/`MEMBER` test. No fallback, no inference, no partial parse of a
  malformed list.
- **The match arm requires a structural bot.** A listed login matches only when the snapshot author
  is structurally a bot: the `[bot]` login suffix (which no user account can carry: GitHub
  usernames cannot contain brackets) or the provider's `Bot` type. A listed non-bot login never
  matches and is reported as inert: ordinary machine-user accounts belong in org membership, not on
  this key.
- **The trust test with the key set.** A PR passes when either arm **positively** succeeds:
  `authorAssociation` is `OWNER` or `MEMBER`, or the author is a structural bot whose login matches
  a listed entry. Neither arm positively passing, including when a field is missing or unreadable,
  is C5, fail closed.
- **The fork test is untouched.** The key widens the trust test only: a listed bot authoring from a
  cross-repository head is still C5. A same-repository head requires push access to the base
  repository, so a listed identity's trust additionally rests on the provider's own permission
  enforcement.
- **The dependency-manager hold wins on intersection.** This key affects *classification* only; the
  babysit-prs cross-tier hold-merge invariant (built-in dependabot/renovate plus
  `babysit_extra_dependency_manager_logins`) affects *merge execution* and is never weakened by it.
  A login on both lists partitions like any other PR and is still never merged autonomously; it lands on the merge-ready report. The two keys are never unified: they answer
  different questions (who is attested to have written this code vs. does this author ship
  third-party dependency payloads).
- **Consumed by the rung partition's trust test, the drain issue-author provenance test, and
  nowhere else.** The value is never forwarded as `--self-logins`, `--extra-bot-logins`, discovery
  scope, or any write or resolution authority, and a trust match never establishes C2; it only
  removes the categorical C5 bar. The PR still needs a close-linked item, and still faces the diff
  check, the rung's promotion cells, and every other withholding in the partition.

## babysit-prs repository-policy keys

Seven `/source-control:babysit-prs` keys describe **repository tooling**: merge method, hold lists,
and the CI and review gate contexts. `/source-control:babysit-prs` resolves them
**per target repository, on every fleet cycle**, from that repository's tracked
`docs/conventions/source-control.yaml` on its **default branch**, read through the contents API
(`gh api repos/<owner>/<repo>/contents/docs/conventions/source-control.yaml`) with no `ref`. It
never reads the launching checkout's working tree or the personal override, so
the layers of "The layers" below do not apply to these keys: the repository's default-branch
YAML is the one repository layer, and the plugin's `userConfig` value (the matching `babysit-prs`
CLI flag) is a deprecated fallback merged per key as below. In the YAML, a list value is a sequence
and every other value a scalar, as the schema declares.

An absent file (HTTP 404 while the repository root listing, `contents/`, is readable) contributes
nothing, and the fallback stands alone. A 404 with an unreadable root may be a hidden
file, so it is an error like any other failure. Any other failure to fetch or parse the file
(another HTTP status, a timeout, a YAML the shared reader rejects, a key holding the wrong shape, an
invalid value) is a repository config error: the merge gate and `request_review` refuse for that repository, and the
snapshot marks its PRs unclassified with an `errors` entry, never merge-ready. Identity and trust keys stay in
`userConfig` permanently, and `branch_issue_pattern` resolves through the layers below. The
split and its rationale are in
[0039-keep-babysit-identity-keys-in-userconfig-and-move-repository-keys-to-the-cascade.md](https://raw.githubusercontent.com/melodic-software/claude-code-plugins/main/docs/adr/0039-keep-babysit-identity-keys-in-userconfig-and-move-repository-keys-to-the-cascade.md).

| Key | Value | Merge mode against the `userConfig` fallback |
|---|---|---|
| `babysit_merge_block_labels` | list of labels | hold list: add-only union |
| `babysit_extra_dependency_manager_logins` | list of logins | hold list: add-only union |
| `babysit_approval_downgrade_logins` | list of logins | hold list: add-only union |
| `babysit_review_bot_logins` | bullet list of logins | `userConfig`-only; the YAML has no such key |
| `babysit_review_settle_minutes` | number of minutes, at least one second | `userConfig`-only; the YAML has no such key |
| `babysit_review_trigger_phrase` | the review-request comment text | `userConfig`-only; the YAML has no such key |
| `babysit_skip_downgrade_logins` | list of logins | remove-only |
| `babysit_merge_method` | `squash`, `merge`, or `rebase` | repository value wins |
| `babysit_review_gate_context` | a check-context name | repository value wins |
| `babysit_ci_gateway_context` | a check-context name | repository value wins |

Merge modes:

- **Hold lists** are the union of the repository list and the fallback list. Either side can add an
  entry and neither can drop one, so a repository-writable file never shortens a hold or removes a
  veto label. The autopilot merge tier is fail-closed on the union: it refuses when the effective
  block labels are empty, so a repository that declares `babysit_merge_block_labels` enables the tier
  with the fallback flag unset.
- **The review pair** is `userConfig`-only: a repository that declares either key is ignored with a
  note on stderr, and the `userConfig` pair applies unchanged. The merge gate clears the settle hold
  as soon as ANY listed reviewer has reviewed the live head, so a repository-writable list that adds
  a login lets that login clear the hold before the operator's reviewer has reviewed, and one that
  replaces the list can swap the operator's reviewer out. Either shortens or removes a hold, so a
  repository does not supply the pair until the maintainer rules on how its pair combines with the
  operator's.
- **`babysit_review_trigger_phrase`** is `userConfig`-only: a repository that declares it is ignored
  with a note on stderr, and the `userConfig` phrase is the text `request_review` posts. The comment
  is posted under the operator's account, so the repository it lands on does not choose its text.
- **`babysit_skip_downgrade_logins`** is remove-only. When the repository declares the key, the
  effective set is the fallback set intersected with the repository list, so a repository can narrow
  the set but never add a login. The fallback is the only way to add one, which is why its use
  raises no deprecation note.
- **Plain overrides** take the repository default-branch value when the repository declares one and
  the fallback otherwise. `babysit_review_gate_context` and `babysit_ci_gateway_context` name the
  checks that must pass before the loop posts the review trigger, so anyone who can write the
  default branch can redirect them; they are read from the default branch only.

Each of the six keys other than the review pair, the trigger phrase and
`babysit_skip_downgrade_logins` prints one deprecation note on stderr per process, naming the
cascade key, whenever its fallback value is used. That fallback is removed in a later minor release,
with a CHANGELOG `Removed` entry, no earlier than 90 days after the release that introduced this
resolver. Until then an operator with several identity domains on one machine can leave those
fallback flags unset and declare the keys in each repository. The `userConfig` values of the review
pair, the trigger phrase and `babysit_skip_downgrade_logins` are not deprecated and raise no note.

## Trust and cost settings

Seven `userConfig` keys decide what the merge path trusts or treats as free:
`unattended_merge_owners`, `review_lane_workflows`, `review_lane_checks`, `owner_decisions_record`,
`free_runner_labels`, `model_leg_actions` and `issue_status_app_login`. None has a layer here: no
`docs/conventions/source-control.yaml` key, no markdown H2 and no invocation argument, since a
pull request can edit any file in a repository and a model can type any argument.
`skills/babysit-prs/scripts/babysit_merge_settings.py` reads them the way
[hook-config-delivery](https://raw.githubusercontent.com/melodic-software/claude-code-plugins/main/lib/references/hook-config-delivery.md)
channel F reads a value: the plugin's `pluginConfigs` entry in the user `settings.json` it finds
from its own install path, then the managed settings files, which win. It reads no environment
variable and no file in a checkout. A copy run from a checkout instead of the plugin cache reads
managed settings only. Every key fails closed when unset, unreadable or malformed; the plugin
README's configuration table gives each key's unset behavior, and its `userConfig` description its
value grammar. A CI job that runs these scripts from a checkout writes the values, from a file on
the default branch, into a root-owned `managed-settings.d/` drop-in before runner isolation, so a
pull request's own head never supplies them.

## The layers

Resolve every read from the repo root: `${CLAUDE_PROJECT_DIR}` when set, otherwise
`git rev-parse --show-toplevel`. A cwd-relative read from a nested directory finds
`<subdir>/docs/conventions/source-control.yaml`, misses the repo-root config, and silently degrades.

When that root is `$HOME` or an ancestor of `$HOME`, or is not inside a git working
tree, team and personal override are **not applicable**: report both with
that reason and skip both repo layers. `parse-branch-issue.sh`
skips both layers and prints `team and personal override not applicable: project root is the
home directory (or an ancestor of it)` or `... project root is not inside a git
repository` on stderr. `/source-control:setup apply` refuses to write in that
state.

`lib/config-root.sh` is the resolver for the scripts and skills that call it: `resolve`, `classify`
(`repo`, `non-repo`, or `home`), and `same` (physical path equality). `parse-branch-issue.sh`
sources it, and `commit` and `pull-request` (`create-body-and-gate.md`) run `classify` before reading the team
or personal override layer. `setup` does not call it: its `check` and `apply` steps apply the same rule
inline (`skills/setup/reference/apply-convention.md`).

Layers, in resolution order, where a later layer refines an earlier one (the
[config-cascade layers](https://github.com/melodic-software/claude-code-plugins/blob/main/lib/references/config-cascade.md#the-layers)):

1. **`${REPO_ROOT}/docs/conventions/source-control.yaml`**: team, tracked. The shared convention
   for the seven convention keys, the layer `/source-control:setup apply` writes by default, and for
   the `babysit_loop_*` keys. The retired `${REPO_ROOT}/.claude/source-control.md` is not read.
2. **`${REPO_ROOT}/docs/conventions/source-control.local.yaml`**: personal override, gitignored. A
   per-machine or per-operator deviation from team policy in one repository, never committed.

There is no user-global file layer, and no `userConfig` option takes its place: the convention keys
are per-repository conventions. Retired `.claude/source-control.md`, `.claude/source-control.local.md`,
and `~/.claude/source-control.md` files are not read.

Each layer is optional, and **fall-through is per key, not per file**. A key absent from every layer
is unresolved even when some layer exists: a personal override contributing only `trailer_policy`
leaves `subject_pattern` as unresolved as no file at all. Each unresolved key falls through
independently to the repo's own `CLAUDE.md`/rules/commit-msg hook, then the bundled Conventional
Commits default, applying that fall-through unconditionally rather than gating it on file presence.

## Merge semantics: per-key override

**A later layer replaces an earlier layer's value key by key, and never drops the base layer
wholesale.** A key absent from a later layer keeps the earlier layer's value.

This is a recorded deviation from the layering convention's concatenating default. Concatenation
suits the first-party `security-guidance` precedent, whose layers are prose blocks that accumulate.
Every key here is a scalar or a closed list: two `subject_pattern` regexes cannot concatenate into a
third valid regex, and a concatenated `trailer_policy` would emit two trailers. This is the layering
convention's sanctioned per-key case.

Worked example: team sets `subject_pattern` to a ticket-prefix regex and leaves `trailer_policy`
unset, and the personal override sets only `trailer_policy: none`. The effective config is the team
`subject_pattern` with the personal `trailer_policy: none`.

**`type_list` is bound to the effective `subject_pattern`, not merged independently.** It belongs to
a Conventional-Commits-shaped pattern, so after the layers merge, an inherited `type_list` is dropped
whenever the *effective* `subject_pattern` is a custom regex, even when the layer supplying that
pattern said nothing about `type_list`. A team `Conventional Commits` plus its type list,
overridden by a personal ticket-prefix regex, resolves to the personal pattern with **no** `type_list`;
keeping it would leave `/source-control:commit` pre-checking against a vocabulary the effective
pattern does not use. Conversely, an effective Conventional-Commits pattern with no `type_list` in
any layer resolves to the bundled 11-type list.

`pr_title_pattern` resolving to `Same as \`subject_pattern\`.` expands against the **effective**
`subject_pattern` after both layers merge, not against the pattern in its own layer.

## Drafting vs enforcement

This document owns **drafting** resolution: how `/source-control:commit` and `/source-control:pull-request`
compose a compliant subject/title, reading both layers with the per-key merge above. A separate
concern owns **enforcement**: how a zero-dependency guardrails hook decides whether an
*already-formed* subject/title is allowed. Both read the team values in
`docs/conventions/source-control.yaml` (enforcement also reads the git-tracked
`docs/conventions/source-control/commit-convention.yml`, then the file the named
`standards_repository` ships, for a key that file lacks) but differ on
purpose: enforcement reads the **team-tracked layer** (a gitignored personal file must never weaken
a blocking gate), and only where none of these sets a `subject_pattern` falls back to the operator's
git-ignored `docs/conventions/source-control.local.yaml`, never merged with a team pattern.
Drafting reads that file as the personal override, which wins over team per key. Enforcement resolves to **POSIX ERE
only**, and treats an unresolved key as **no enforcement**, never the bundled Conventional Commits
default. That contract, the regex-dialect normalization, and the resolver live in
`${CLAUDE_PLUGIN_ROOT}/lib/resolve-convention-pattern.sh` (canonical `lib/resolve-convention-pattern.sh`).

## Consumer `.gitignore`

The personal override convention needs one line in the consuming repo, the config-cascade line for
the convention home:

```gitignore
docs/conventions/**/*.local.*
```

`/source-control:setup apply layer=team` appends the line when it is missing and announces the
edit; it is the only write this plugin makes to the consumer's root `.gitignore`. `layer=local`
never edits it and fails with a recommendation when the personal override is exposed. An existing
`.claude/**/*.local.*` line, which covered the old personal override, is left as it is.

## Failure modes

- **Team layer gitignored → hard STOP.** Teammates would never receive the shared convention.
  Surface the matching rule and stop; do not degrade silently.
- **Personal override not ignored, or already tracked → FAIL, with different remediations.** The personal override
  is personal by contract; a committed one leaks a per-operator deviation into team history. Fix a
  missing ignore rule with the `.gitignore` line, and an already-tracked personal override by untracking it,
  since an ignore rule never applies to a file already in the index.
- **A layer is malformed** (a non-machine-checkable `subject_pattern`, for example) →
  surface the error, name the layer, and resolve as if that layer were absent. Two exceptions stop
  instead of falling back: a team YAML the shared reader rejects stops the lookup for that key
  ([The config files](config-resolution.md#the-config-files)), and a `branch_issue_pattern` layer whose YAML cannot be
  parsed or whose pattern fails validation stops resolution.
