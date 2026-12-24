# Ecosystem resolution

A versioned, marketplace-wide contract for how a skill finds a consuming repository's language,
framework, tool, library and command choices. A generic skill reads those choices from the
repository it works in; it ships none of its own.

This directory is the source of truth: this README (run kinds, recording, the record table,
carriers, versioning) and [`generic-resolution.md`](generic-resolution.md) (the seven-step text a
carrier plugin holds as a synced copy).

## Scope

The contract owns the procedure: the order a skill reads, infers and asks in, and what it may do
when nothing resolves. It does not own the records it reads:

- [`ecosystem-commands`](../../../lib/references/ecosystem-commands.md) owns the schema and examples of the
  per-ecosystem command file. That contract is not widened by this one. Where nothing resolves, a
  generic skill takes step 7 of the generic text (an unresolved report). A record's commands run only when a person asks a skill such as
  `/toolchain:lint` or `/toolchain:check`; no hook runs them (the
  [check-placement convention](../../../lib/references/check-placement.md), "Hooks run the shipped adapter").
- [`standards`](../standards/README.md) owns the standards index and its paved-path row. Where its
  resolution ladder ends in safe ecosystem defaults, a generic skill resolving a language,
  framework, tool or library choice takes step 7 instead.
- [`enforcement-ladder`](../enforcement-ladder/README.md) owns the order of enforcement mechanisms
  and where a repository reorders it.

## What may name an ecosystem

A generic skill ships no language, framework, tool, library or command choice, and no last-resort
default. A shipped default runs the wrong command in a repository its author did not anticipate, and
that repository cannot tell that a default ran in place of its own tool. Shipped text that names an
ecosystem specific is a review finding unless it is a tool name the skill's own behavior depends on
detecting, a link to the platform the skill runs on or the provider behind its adapter, or one of
these kept classes:

| Kept class | What it is | Condition |
|---|---|---|
| Executed adapter | code a script runs to parse or drive a named tool | it names each file or value it cannot read, and accepts a value it has no adapter for, reporting that no shipped adapter covers it |
| Security or safety floor | a check that holds whatever the consumer chose, such as a secret pattern or a guard on a destructive command | removing or narrowing one is the owner's decision each time |
| Declared-ecosystem surface | a plugin or skill whose purpose is one ecosystem | it declares that scope at the coupling site |
| Kept-adapter operation | text on how to install, run or read the output of a tool a kept adapter drives, needed because the model does not read the script | it sits once in the skill's own reference page and names no tool the adapter does not drive |
| Measured fact | a recorded measurement or probe of an outside tool that contradicts what a model would otherwise do, or that pairs a rule id of ours with an outside diagnostic | it is kept only while a targeted eval case fails without it, as one row marked `portability-ok: measured <case-id>`, and moves to the consumer's record when a record key can hold it |
| Source citation | a documentation URL or name for a reader to consult | it is never one ecosystem's tool documentation or an example written for one stack |

A record of this marketplace's own files, keys, rule ids, scripts or behavior, and the upstream source
of a kept script's patterns, is not a choice made for the consumer, so this table does not apply to it.

## Run kinds

Two run kinds, and the procedure differs only in what each may do.

| Run kind | Who is present | May ask | May write a record |
|---|---|---|---|
| attended | a person who can answer a question now | yes, once per choice | after the person says yes |
| unattended | nobody, or nobody known to be present | no | no; a lane may propose one, as the recording rule says |

The detector runs once, before the first read, and stops at the first check that holds:

1. The invocation says it is unattended: an `--unattended` argument, a scheduled, loop or CI lane,
   a headless run, or a subagent an unattended run dispatched. The run is unattended.
2. A person is in the session and can answer now. The run is attended.
3. Otherwise the run is unattended: a run that cannot tell counts as unattended.

An unattended run keeps the limits in the generic text's "Unattended limits" section.

## Resolution procedure

The procedure is the seven steps in [`generic-resolution.md`](generic-resolution.md): decide the
run kind, read the record, read what the repository states, infer from its files, ask (attended
only), record (attended only), and report what stays unresolved. A skill that follows it cites its
plugin's copy and never restates the steps: separate copies written per skill drift apart, as the
command tables in `/toolchain:check` and `/toolchain:lint` once did.

Two guarantees hold across every step:

- **Repeatable.** A recorded choice is read before any inference, so the same repository run twice
  gets the same choice.
- **No bundled choice.** When nothing resolves, the skill skips the step and says so. It never
  falls back to a language, framework, tool, library or command it ships.

## Recording rule

- A choice is written to its record only by offer and acceptance. In an attended run, acceptance
  is the person's yes in the session.
- An unattended run writes no record. A lane may instead propose one in a pull request, holding
  only commands that pass the unattended limits. For an ecosystem record (a
  `docs/conventions/ecosystems/<ecosystem>.yaml` file) a merged pull request counts as acceptance. Every
  other record still needs a person's yes.
- A record is written where the record table puts it, through the writer the table names, never
  into a file the skill picks itself.

## Record table

| Choice | Record | Owner | Writer |
|---|---|---|---|
| A build, test, lint or format command for one ecosystem | `automation.json#conventions.ecosystems.<ecosystem>`, else `docs/conventions/ecosystems/<ecosystem>.yaml`, over the organization's record when it has one (its [Org layer](../../../lib/references/ecosystem-commands.md#org-layer)) | [`ecosystem-commands`](../../../lib/references/ecosystem-commands.md) | `/toolchain:setup apply <ecosystem>`, the one writer of `fix-cmd` and `lint-cmd` (a format or lint plugin's setup drafts them for it); a lane's record pull request, once merged. No plugin writes the organization's record |
| A language, framework or library convention, or a review criterion | the standards index and the files its rows route to | [`standards`](../standards/README.md) | the standards setup, on acceptance |
| The chosen way for a repeated task | the file the index's `paved-path` row routes to | [`standards`](../standards/README.md#paved-paths) | `/discipline:reuse-or-replace`, after a yes |
| The order of enforcement mechanisms | the project instructions | [`enforcement-ladder`](../enforcement-ladder/README.md#reordering) | the person |

The generic text carries the Choice, Record and Writer columns of this table in its own words,
with the default paths spelled out, so a carrier's copy works offline. A new row changes both files in the same pull
request.

## Carrier rule

A carrier is a plugin holding a synced copy of a contract text; here, of `generic-resolution.md`.

- A plugin is a carrier only while one of its skills still takes a language-specific step after
  its cut. It joins or leaves in the pull request that changes that fact.
- `scripts/sync-shared-copies.sh` generates each copy and `scripts/shared-copies.txt` lists it,
  the same as the other contract texts with plugin copies.
- A carrier's skill cites its own copy. It never cites this README or the canonical file by path.

## Versioning

The contract version is the `ecosystem-resolution` key in `generic-resolution.md`'s frontmatter,
so every copy states which version it carries. Git history records each change.

- A wording change: patch.
- A new record row, or a new signal in the detector: minor.
- A guardrail change: major. The guardrails are the unattended limits, the rule that an unsure run
  counts as unattended, reading the record before any inference, writing a record only on
  acceptance, and shipping no bundled choice.

Every change to `generic-resolution.md` regenerates the copies, and each carrier takes a version
bump.
