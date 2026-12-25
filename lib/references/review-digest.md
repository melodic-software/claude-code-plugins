# Review Digest Convention

When `/review:explain-change` builds or offers a change digest for a pull request. This file is
the owner doc for the `review-digest` cascade concern. The team layer is
[`config/review-digest.yaml`](../../config/review-digest.yaml), validated by
`plugins/review/schemas/review-digest.schema.json`; this file holds the policy prose.

## The policy

`digest_policy` takes one of three values:

- `off`: the digest is never offered or built unasked.
- `offer` (the default): the skill offers the digest when any trigger below fires, and stays
  quiet when none does.
- `always`: the skill builds the digest when the pull request is marked ready. At any other
  point it behaves as `offer`. `/source-control:pull-request ready` invokes the skill with
  `--event ready` right after it marks the pull request ready.

A reader who invokes the skill directly has asked for the digest. That request is the explicit
argument tier, so the skill builds it whatever the policy says.

Whatever the policy, the digest never posts to the pull request, never comments on it, and never
sets a check status. It does not gate merge.

After a pull request is ready, `on-pull-request-unblock` (`unblock-pull-request.yml`) can remediate
failing checks or review feedback and push a commit to the branch, so a digest built while
unblocking runs may describe a head that is about to change.

## The triggers

Under `offer`, any one of these fires the offer:

| Trigger | Fires when | Key |
|---|---|---|
| files | the pull request changes more than `max_files` files | `max_files` |
| changed-lines | additions plus deletions exceed `max_changed_lines` | `max_changed_lines` |
| blast-radius | the assessed blast radius is one of `blast_radius` | `blast_radius` |
| risk-path | a changed path matches one of the `risk_paths` globs | `risk_paths` |
| label | the pull request carries the `opt_in_label` label | `opt_in_label` |

`risk_paths` globs use `**` for any number of directories and `*` or `?` within one path
segment. A layer's `risk_paths` holds at most 64 globs of at most 256 characters each; a longer
list or glob makes that layer's `risk_paths` invalid, and the layer below supplies it. A change to any file this convention or the rendered-views `medium` key reads fires
risk-path whatever `risk_paths` holds. An empty `opt_in_label` turns the label trigger off. The blast radius comes from the
plan or a `/review:quality-gate downstream` pass, as LOW, MEDIUM, HIGH, or CRITICAL.

## The keys and their layers

Layers resolve per the
[config-cascade convention](../../lib/references/config-cascade.md), per-key override, a later layer replacing
an earlier one key by key:

1. `userConfig`: the review plugin's options `digest_policy`, `digest_max_files`,
   `digest_max_changed_lines`, `digest_blast_radius` and `digest_risk_paths` (each a JSON list),
   and `digest_opt_in_label`. An empty option is unset, so an empty `opt_in_label` needs a file.
2. team: `config/review-digest.yaml` (or `docs/conventions/review-digest.yaml` as fallback), the only team file. An invalid value in it falls to
   the layer below.
3. personal override `config/review-digest.local.yaml` (or `docs/conventions/review-digest.local.yaml` as fallback), the same keys as the team file.

Old `~/.claude/review-digest.json` and `.claude/review-digest.local.json` files are not read.

The result names the layer that supplied each value (`team <commit>:<path>`, `userConfig`,
`personal-override <path>`, or `default`). Quote
glob values in the YAML files (`"**/hooks/**"`), since a plain `*` opens an alias.

The team layer, and the rendered-views team file, are read from the pull request's base commit
(`baseRefOid`), never the working tree, so a checked-out pull request cannot configure its own
digest. When that commit is not in the clone, the team layer is skipped with a warning. The
personal override applies only when untracked, in any letter case, and is refused when the file or
a directory on its path is a symlink, or when such a directory is itself a tracked entry (a
submodule or a tracked file) or holds a `.git`; one that is not gitignored is reported and still
applied.

An explicit `--policy` argument beats every layer. An unknown key is inert, and an invalid value
is reported and ignored. Lists replace whole. No key is policy-floor: each one only decides when a
reader is offered a view.

Where a built page goes is the `medium` key of the
[rendered-views concern](rendered-views.md#the-rendered-views-settings), not a key
here. The skill's shipped default is `artifact`, so with no setting deciding `medium` the page is
published as a private Artifact on claude.ai, but only when the repository's visibility is
`PUBLIC` and no hunk looks like a credential. Otherwise the page stays a local file and the reader
is told the opt-in: the review plugin's `medium` option set to `artifact`, which publishes whatever
the visibility. A team `artifact` or `hosted` value is ignored with a notice: a team file never
publishes. The session names claude.ai as the destination before it publishes. A reader who keeps
digests on their machine sets the review plugin's `medium` option to `file`.

## Named readers

- `plugins/review/skills/explain-change/SKILL.md` and `plugins/review/schemas/review-digest.schema.json`
- `plugins/source-control/skills/pull-request/reference/ready-for-review-publish.md`
- `lib/references/reviewer-media.md`
