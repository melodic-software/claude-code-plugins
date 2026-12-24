# Changelog for the standards convention

## 2.0.6 - 2026-12-24

The org layer's repository is named by `conventions.standardsRepository` in the root
`automation.json` first, then by `standards_repository`. In the org repository itself, the composed
review criteria are its merged `REVIEW.md`, once. A refused citation leaves out the text it belongs
to with everything that depends on it, not one line, and a file pattern in a code span is no
citation. A repository name that is not `<owner>/<repo>` gives exit 4, not 3. The schema, the index
shape and the rungs are unchanged.

## 2.0.5 - 2026-12-19

Clarification. "Reading it" states that the reader prunes subscribed checkouts after each read,
keeping the one read, the most recently used other and any used within the last day, and
"Reports" adds the notice for a layer whose earlier checkout was pruned. The layers, the schema,
the index shape and the rungs are unchanged.

## 2.0.4 - 2026-12-14

Clarification. Emphasis capitals in the resolution ladder, the ambient-content rule, setup's
guards and the directional migration rule are now plain words. The layers, the schema, the index
shape and the rungs are unchanged.

## 2.0.3 - 2026-12-08

Clarification. The index example's frontmatter names a current contract version, and the
user-global layer and review-criteria text drop version-relative wording. The layers, the schema,
the index shape and the rungs are unchanged.

## 2.0.2 - 2026-12-02

Clarification. A linked `## Contents` block lists the contract's sections. The layers, the
schema, the index shape and the rungs are unchanged.

## 2.0.1 - 2026-11-29

Clarification. "Reading it" documents `org-standards.sh --cached` for `dir`, `index` and
`guidance`: it reads the cached clone within the TTL and never fetches, exiting 4 with no cached
clone or one past the TTL. Versioning names the patch level (a clarification that changes no
schema, key, column or rule an index follows) and makes every version comparison read
major.minor only, so the Tolerant reader and setup's Migration no longer report an index whose
version differs only in the patch. An index at 2.0.0 conforms with no change. The layers, the
schema, the index shape and the rungs are unchanged.

## 2.0.0 - 2026-11-28

Breaking. The concern file moves to `docs/conventions/standards.yaml`, which gains `guidance_dir`
and `standards_repositories`; a new guidance layer; `topics` becomes `surfaces`; each
`subscriptions` line gains a fourth field.

- **Guidance layer:** a repository read as the org layer or a subscription may name a guidance
  index with `guidance_dir` (no default). Its printed copy carries `kind: guidance` beside
  `standards-contract`. Guidance sits below every standards layer, review cites it only as an
  advisory finding, and it never enters the review criteria. `org-standards.sh guidance` prints
  the org layer's printed guidance index (exit 5 when none). The Resolution ladder's "Guidance
  layer (every rung)" paragraph replaces "Adopted shipped concepts".
- **Team and repository lists:** `standards_repositories` in the org layer's concern file and in
  the current repository's (read from its default branch, never the working tree) are honored
  when that repository's owner is in the person's `trusted_owners`. Order team, repository,
  personal; a repository listed twice is read once, at its last listing.
- **Drift:** index drift and the diff on a `ref` change are reported for the guidance index too.

Migration:

- Move `.claude/standards.yaml` to `docs/conventions/standards.yaml`. A repository with only the old
  file is reported ("moved to docs/conventions/standards.yaml in standards-contract 2.0.0; not
  read") and gets the defaults; the old file is not read.
- Rename each subscription's `topics` to `surfaces`. An entry still using `topics` is reported
  ("topics was renamed surfaces in standards-contract 2.0.0") and skipped.
- A consumer parsing `org-standards.sh subscriptions` reads four tab-separated fields:
  `<repo>@<sha>`, the checkout root, the printed standards index or `-`, the printed guidance
  index or `-`.

## 1.3.2 - 2026-11-28

Clarification. Paved paths now names every carrier of the ecosystem-resolution contract among the
readers of the `paved-path` entry. The Resolution ladder notes that under the ecosystem-resolution
contract, a merged pull request counts as acceptance of a lane's proposed record for ecosystem
records (`docs/conventions/ecosystems/<ecosystem>.yaml`) only; every standards index, standards
file and paved-path entry still requires a person's explicit yes. The layers, the schema, the index
shape, the rungs and the migration rules are unchanged.

## 1.3.1 - 2026-11-26

Clarification. The Resolution ladder gains "Adopted shipped concepts": a consuming stage that loads
a standards file citing shipped concept ids runs `/engineering-concepts:lookup` (if enabled) with
`--counterweights-of` on those ids and keeps each printed counterweight or conflict line beside its
entry. The planning, review, improvement and discovery plugins carry the binding, the discovery
plugin newly, with its own `scripts/org-standards.sh`.

## 1.3.0 - 2026-11-25

Additive. A fifth layer, personal subscriptions: the user-global index's frontmatter may list
`standards_repositories` (`repo`, `topics`, `ref`, `only_in`, `except_in`, in block style) and
`trusted_owners`, both read from that index only. A trusted owner's repository is read live from
its `main`; any other must be pinned to a full commit SHA reachable from one of its branches or
tags, else it is refused. Subscribed layers add or tighten only, below the user-global layer's own
files and below every team-tracked standard; a repository that is also the org layer is read once,
there. Subscriptions add no `REVIEW.md`. `org-standards.sh subscriptions` prints each subscribed
layer with its checkout and its (topic-filtered) index, reports malformed entries, refusals and
index drift, and prints the index diff when a pin moves; `STANDARDS_SUBSCRIPTIONS_DISABLED=true`
skips them for a session. A user index that uses the list declares 1.3.0; one declaring an older
version is still read and reported. Validation tightens:
a repository name made only of dots (`.`, `..`) is not `<owner>/<repo>`, for `standards_repository`
and for every subscription entry, so a cache path cannot resolve outside its cache root. A layer
read from another repository (the org layer and each subscription) is confined to its checkout:
a `standards_dir` or `File` value that is absolute, has a `..` segment or resolves (symbolic links
included) outside the checkout is reported and dropped, as are an org `REVIEW.md` or
`.claude/standards.yaml` that resolves outside it and an org `REVIEW.md` line whose
`<path>.md#<heading>` citation does; every `.md` or `.markdown` token on a line, and every code
span or `<...>` construct, including one that crosses a line break, is checked as a reader would
resolve it (code-span padding trimmed, percent-escapes decoded, a `?query` cut, Unicode format and
invisible separator characters removed, any case), a construct crossing a line break drops every
line it covers, and C0, DEL and C1 control characters in the printed criteria are escaped. Every
checkout, the org layer's clone and refresh included, writes a committed symbolic link as a plain
file, and an org cache that holds one or allows them, from an earlier reader, is deleted without
following a link and cloned again. A new `citations` command prints the citations in the composed
criteria a consumer may open, in every composition (org and repository, override, no org layer):
each single-backtick code span on one line shaped `<path>.md#<heading>` (letters, digits, `.`, `_`,
`-`, `/`; no `..` segment) whose path resolves to a regular file inside its own checkout, printed
as the citation, a tab, and `<absolute path>#<heading>`. `review` prints the criteria text alone,
so no `REVIEW.md` text can add to the citations. Consumers open a `REVIEW.md` citation only from
`citations`, never by resolving the criteria text.
The `trusted_owners` and `standards_repositories` keys are found however YAML lets them be written
(quoted, or with a space before the colon), in a repository layer too, where `trusted_owners` is
reported as ignored; a `trusted_owners` that is not a block list trusts no owner and is reported,
and either key nested under another key is reported and not read. `index` and
`subscriptions` now print a new index written under the reader's cache state, never inside a checkout, built only from the `standards-contract`
version, the table header and each well-formed row of the `Surface | Applies when | File` table
rebuilt from its cells (no prose or other line is copied; every other line holding a `|` is
reported and dropped), with a `Surface` that is an id and each kept row's `File` the absolute path
it resolves to inside the checkout. Consumers read another repository's index only through that
copy, never by running the ladder at its checkout. Every clone, fetch, `ls-remote`, checkout and
lazy object fetch gives up after `ORG_STANDARDS_GIT_TIMEOUT` seconds (default 60) and never
prompts. Every git command the reader runs ignores the system and global git config, passing
through only the user's proxy, CA, `core.sshCommand`, `url.<base>.insteadOf` and `credential.*`
settings (their `include` and `includeIf` sections followed, a `gitdir:` or `onbranch:` condition
matched against the `--root` repository), handed to git in `GIT_CONFIG_COUNT` environment
variables rather than on a command line, so a private repository loads with the person's own
credential helper or SSH key, never through a prompt, with hooks and fsmonitor off, so no hook,
fsmonitor, filter driver (git-lfs included) or template from that config runs. No redirect is
followed, so credentials go only to the configured host; a repository that answers with one is
reported with a pointer to name its new location. A git command that needs no repository (clone, `ls-remote`) runs
in the cache directory, reading no config of the repository the reader runs from or of one
enclosing the cache, and no transport but `https`, `ssh`, `git` and `file` runs. A symbolic link at
an owner directory or an entry of the cache is removed before the entry is read or built, so every
checkout is built inside the cache. Every value the reader's reports quote, from a repository, the
user-global index or the environment, shows each C0, DEL and C1 control character and each byte
outside valid UTF-8 as `\xNN`, and a `STANDARDS_DIR` holding one is refused, as is a cache
directory holding one when an org layer or a subscription needs it.
A `ref` naming an annotated tag object reads the commit it tags. Reader
state moves to `.state/` in the cache directory. An index at 1.2.0 is
older than the bundled contract, so setup offers the guided migration, which changes nothing but
the version.

## 1.2.0 - 2026-11-24

Additive. A fourth layer, the org layer: the team layer of the repository a consumer's
`docs/conventions/source-control.yaml` names in `standards_repository`, read from its `main`
(`STANDARDS_DIR` in CI, else a cached shallow clone) below the team layer, which adds to it or
replaces an org file by name. The review criteria in effect are the org `REVIEW.md` with the
repository's `REVIEW.md` appended, or the repository's alone when its first non-blank line is
`<!-- review-base: replace -->`. Consuming plugins bundle `scripts/org-standards.sh`. A repository
without `standards_repository` resolves exactly as before. An index at 1.1.6 is older than the
bundled contract, so setup offers the guided migration, which changes nothing but the version.

## 1.1.6 - 2026-11-17

Wording only. The index example drops its `csharp` row, the Surface column no longer lists
`csharp`, `python` and `markdown` as example surface ids, and the pointer-pattern bullet drops its
C# directive, so the shipped text names no ecosystem (ADR 0101). The layers, the schema, the index
shape, the resolution ladder and the migration rules are unchanged.

## 1.1.5 - 2026-11-13

Resolution ladder. Planning and implementing skills also read the repository's review-criteria
index, `docs/review/README.md` when present, and load only the files its rows match to the change.
The rungs, the schema, the index shape and the migration rules are unchanged. An index at 1.1.4 is
older than the bundled contract, so setup offers the guided migration.

## 1.1.4 - 2026-11-12

Wording only. The memory-rules pointer in the `.claude/rules` seam no longer carries an as-of date
or recheck trigger, per the upstream-drift convention 5.0.0. The layers, the precedence rule, the
schema, the index shape and the migration rules are unchanged.

## 1.1.3 - 2026-11-04

Wording only. The personal layer, `<standards_dir>/*.local.md`, is called the personal override
rather than the personal overlay, matching the config cascade. The layers, the precedence rule, the
schema, the index shape and the migration rules are unchanged.

## 1.1.2 - 2026-11-01

Resolution ladder. Rung 4 now names a `CODING_STANDARDS.md` and a `CONTRIBUTING.md` at the
resolution root as inference sources, beside docs directories, ecosystem configs and a standards
location declared in `CLAUDE.md`, and setup's bootstrap step 1 reads them too. The other rungs,
the schema, the index shape and the migration rules are unchanged. An index at 1.1.1 is older than
the bundled contract, so setup offers the guided migration.

## 1.1.1 - 2026-10-21

Wording only. The Paved paths section's readers bullets now name a writer: `reuse-or-replace` is
the one skill that writes entries, and only after the user says yes, with other skills proposing
entries to it. It also names `plan`, `implement` (only the entries for the concerns the paths it
edits touch) and review as readers. The index shape, the resolution ladder and the migration rules
are unchanged. An index at 1.1.0 is older than the bundled contract, so setup offers the guided
migration.

## 1.1.0 - 2026-10-04

Additive. The Surface column gains the recommended kind `paved-path`, and a new Paved paths
section says what that row's file holds (per concern: the chosen way and the check that enforces
it) and who reads it: review's `quality-gate` and `fanout` pass the file to the `code-reviewer`
agent, and discipline's `reuse-or-replace` reads it on demand. No plugin ships default paved
paths. The index shape, the resolution ladder and the migration rules are otherwise unchanged. An
index at 1.0.3 or earlier is older than the bundled contract, so setup offers the guided migration.

## 1.0.3 - 2026-10-10

Wording only. The `.claude/rules` seam no longer says a rule fires only on a file read: it says a
rule fires when Claude works with a matching file and points at the memory page's path-specific
rules section for what loads one. The schema, the index shape, the resolution ladder and the
migration rules are unchanged. An index at 1.0.2 is older than the bundled contract, so setup
offers the guided migration.

## 1.0.2 - 2026-10-03

Wording only. The binding copy in a plugin is now generated by `scripts/sync-shared-copies.sh`
with a generated-file header above the contract text, so the contract no longer calls the copy
byte-identical or synced verbatim. The schema, the index shape, the resolution ladder and the
migration rules are unchanged. An index at 1.0.1 is older than the bundled contract, so setup
offers the guided migration.

## 1.0.1 - 2026-09-30

Wording only. The contract's prose drops its em dashes for the punctuation each sentence needs,
and the example index in it carries the new version. The schema, the index shape, the resolution
ladder and the migration rules are unchanged. An index at 1.0.0 is older than the bundled
contract, so setup offers the guided migration.

## 1.0.0 - 2026-07-17

Initial contract:

- Three additive layers on one precedence-inversion rule: user-global
  `~/.claude/standards/`, team-tracked `<standards_dir>/` (default
  `docs/standards/`), gitignored `*.local.md` personal overlays. Personal
  layers add or tighten only; direct conflict → team wins; provenance
  named when a personal rule shapes output.
- Thin routing index at `<standards_dir>/README.md` with a normative
  presence test (`standards-contract` frontmatter key), Surface /
  Applies-when / File columns, external rows with a validation duty, and
  forward-slash paths against the git top-level resolution root.
- SRP standards files (pure prose, no frontmatter) with a soft ~200-line
  size budget and selective section reads.
- Tracked concern file `.claude/standards.yaml` (`standards_dir`), shaped
  by `standards.schema.json`.
- Six-rung resolution ladder with a no-silent-writes guarantee, an
  ambient-content rule, and a tolerant-reader rule.
- `.claude/rules` division of content: rules push, standards pull;
  pointer pattern instead of imports or restated content.
- Normative setup-and-migration procedure: idempotent re-runnable
  bootstrap (run twice, no diff), conforming-index short-circuit,
  hand-authored-README confirmation gate, setup-owned
  `<standards_dir>/.gitignore` for overlays, and DIRECTIONAL version-delta
  handling (older index → guided migration; newer index → best-effort
  read plus "update the plugin", never a downgrade).
