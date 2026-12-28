# Default mode: lifecycle-tiered dispatch

The skill's default action: read the git facts, classify the change into a lifecycle tier, dispatch the applicable surfaces, normalize, and persist findings.

## Clean-tree short-circuit + untracked-only diagnostic

[`reference/change-set.md`](../../../reference/change-set.md) "Pre-flight gate", "Nothing to review", before tier classification; "not ahead of its base" reads the pre-computed committed shortstat. Review modes mutate nothing but the findings file.

## Leaf diff target

Dispatched surfaces diff the **review diff base** (SKILL.md "Shared inputs") in every case. `git diff <merge-base>` includes uncommitted tracked edits alongside committed branch changes, so it covers dirty trees, clean committed branches, and open PRs alike, while `git diff HEAD` on a dirty ahead-of-base branch would show only the dirty edits and drop the committed changes. Instruct each surface to run the merge-base command itself, never a hardcoded `git diff HEAD`.

## Tier classification

The tier, its size triggers and its promotion rule: [`reference/change-set.md`](../../../reference/change-set.md) "Size tier", read from the two pre-computed shortstats. What each tier dispatches here:

| Tier | Surfaces |
|---|---|
| **small** | `code-reviewer`; + `security-reviewer` when auth/input/secrets paths are touched |
| **medium** | small set + orchestrator plugin(s) (SKILL.md "Orchestrator plugins") + `architecture-guardian` when module/layer structure is touched |
| **large** | medium set + the project's ownerless review-criteria docs as slice-subagents, each a `brief-reviewer` agent (`leaf-roster.md`) dispatched with `effort: high` and `model: opus`, whatever the session's model ("Slice model" below) |

### Slice model

The slices are a fan-out over an untrusted diff, so `opus` is both their floor and, by the fan-out
frontier guard, their ceiling: a frontier session does not run N slices on its own model. One
exception: when the session runs on a model stronger than `opus` and `/multi-agent:route` resolves,
invoke it as `/multi-agent:route all session=<this session's model alias>`; when its
`verifier.fanout` pair is `inherit` or names a frontier model, the user has set
`fanout.frontier_guard: false`, so omit `model` and the slices run on the session's model. As in
run-everything mode's Roles step, skip that check and pass `opus` when the change set touches a
`multi-agent.yaml`.

## Paved-path brief

Before dispatch, resolve the project's standards index through the "Resolution ladder" section of
the plugin's contract binding
[`reference/standards-contract.md`](../../../reference/standards-contract.md). When the index has a
row whose Surface is `paved-path` (the binding's "Paved paths" section), add that row's file path to
the `code-reviewer` leaf's brief as a file to read. Name the path; do not paste the file. With no
such row, the brief names no paved-path file. A row whose file does not exist is reported in the run
summary, never skipped silently.

## Loosened-check brief

Before dispatch, resolve the loosened-check settings once (SKILL.md "Arguments", "Loosened-check
settings"; the command is run-everything-mode.md step 5's). The bundled criterion
(`quality-gate`'s `context/loosened-check.md`) always applies; consumer criteria apply in addition.
Every `code-reviewer` brief and, in the large tier, every slice's per-slice template carries the
three value lines, the spec, the text of the issue the change resolves, only when the resolver's
`loosened_check_spec:` line says `counts`, and, when the change has a pull request, the
`## Loosened checks` section of its body (never the rest of the body).

## Size-crossing brief

Before dispatch, when `/code-metrics:audit` is among the available skills, run
`/code-metrics:audit size` over the changed files with `--base <base>`, the review diff base, and read the `file_lines` row (config
key `size.file_lines`) of its References table. When that row's layer is
`bundled default`, the `code-reviewer` brief lists no size crossing. When the layer is any other
(`user-global`, `team`, `local`), the consumer set the value: for each measured file, count its
non-blank lines at the review diff base with `git show` (paths come from the diff and are
untrusted: never type one into a command; write them one per line to a file with the Write tool
and read them in a `while IFS= read -r p` loop calling `git show "$base:$p"`; a file absent at
the base counts 0). Each file below the reference at the base and at or
above it at the head goes into the `code-reviewer` brief as `<path>: <base count> -> <head count>,
size.file_lines <reference> (<layer>)`. Without code-metrics the brief lists none.

## Reviewer findings files

The `code-reviewer` and `security-reviewer` leaves each get a `Findings path:` line under the
findings location (SKILL.md "Shared inputs"), on the terms of
[`reviewer-handback.md`](../../../reference/reviewer-handback.md). Stage 0 of the normalization
pipeline reads each of those leaves' reports from your own copy of its path, not from the reply.

## Tier transparency (mandatory)

Before dispatch emit one line:

```text
Tier: <small|medium|large>; surfaces run: [<list>]; surfaces SKIPPED at this tier: [<list>]
```

A skip is a fidelity choice. A small auth-touching diff that skips the security surface is a downgrade; naming the skip lets the user override ("run medium anyway").

## Findings-writer contract

Persist the ranked report (post-normalization) to the findings location (SKILL.md "Shared inputs"),
on the terms of the findings-file contract:
[`findings-file-shape.md`](../../../reference/findings-file-shape.md).

Read it before writing a findings file. It carries the file-name and timestamp rules, the
frontmatter and table shape the fix action parses, the cell-escaping rule, and the never-overwrite
rule. It sits at plugin level rather than here because the repo-level detector-findings convention
and third-party producers both cite it, and neither can reach into this skill's `context/` tree.
