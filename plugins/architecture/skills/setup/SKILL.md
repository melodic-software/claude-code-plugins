---
description: "Check (read-only default) or apply architecture setup: convention-home binding and topic doc (architecture_dir, landscape_dialect, component_layers)."
argument-hint: "[check|apply] [home=<dir>] [<architecture_dir|landscape_dialect|component_layers>=<value> ...]"
user-invocable: true
disable-model-invocation: true
---

# Setup

## Purpose

Setup for the architecture plugin's topic-doc configuration (`architecture_dir`,
`landscape_dialect`, `component_layers`), which lives as a convention doc at the consumer's
convention home per the consuming marketplace's config-cascade expression doctrine. Every `map-*`
skill reads `architecture_dir`; the key reference's Keys table names the readers of the other two
keys, including the `improve` skills that read `component_layers`.

`check` inspects and reports PASS/FAIL/INFO with one remediation line per FAIL; `apply` converges
exactly two consumer artifacts, the marked pointer-line region in the root instruction file and the
topic doc `<home>/architecture/README.md`, and nothing else.

**Arguments.** `[check|apply] [home=<dir>] [<architecture_dir|landscape_dialect|component_layers>=<value> ...]`.
Full form of the key slots: `architecture_dir=<repo-relative path>`,
`landscape_dialect=<structurizr|mermaid>`, `component_layers=<outer,...,inner>`. Each key,
`home=` included, is given at most once; `apply` refuses a repeated key before any step runs (see
the argument check at the start of `apply`).

Action routing: no argument or `check` runs the check.

The key reference is `${CLAUDE_PLUGIN_ROOT}/reference/config.md` (keys, topic-doc location,
resolution order, defaults). Read it first; this skill reports against that contract rather than
restating it.

## `check` (read-only)

Run the resolver and report by exit code. The outcomes are distinct and never collapsed:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/lib/resolve-convention-home.sh" --root "${CLAUDE_PROJECT_DIR}"
```

Then read `<home>/architecture/README.md` when a home resolved. Emit one table, `Check | Result |
Detail`, with a remediation line under it for every FAIL row. The rows to cover:

| Condition | Result | Remediation line |
|---|---|---|
| Resolver exit 1: no pointer line in any root instruction file | FAIL | `/architecture:setup apply home=<dir> architecture_dir=<path>` writes the pointer region and the topic doc. Inference may propose a home; only your confirmation binds it. |
| Resolver exit 3: FAIL with a cause (two pointer lines in one region, unterminated or nested region, invalid pointer path, missing target directory) | FAIL | Surface the resolver's own message verbatim, then route that exact cause through `apply`'s interview. Never guess a home around it. |
| Resolver exit 2: usage or root error | FAIL | Report the message; the environment, not the declaration, is the fault. |
| Resolver exit 4: the region holds a `declined` line | FAIL | Report the resolver's message verbatim. The repository declined a convention home, so no topic doc applies and `architecture_dir` stays undeclared; `map-*` runs then need `--out <dir>` or an operator-confirmed `architecture_dir`. Do not propose a home. |
| Resolver exit 5: not applicable (the root is `$HOME`, an ancestor of it, or not a git work tree) | FAIL | Report the resolver's message verbatim; no convention home applies at this root. As with exit 2, the environment, not the declaration, is the fault. |
| Home resolved, but `<home>/architecture/README.md` does not exist | FAIL | `/architecture:setup apply architecture_dir=<path> [landscape_dialect=<structurizr\|mermaid>]` creates the topic doc at the resolved home. |
| Topic doc exists and carries an unknown key, a `landscape_dialect` outside `structurizr` / `mermaid`, or a `component_layers` value that is not a comma-separated list of layer names | FAIL | Name the offending key or value and the accepted set from the key reference. The known keys are `architecture_dir`, `landscape_dialect`, and `component_layers`; a key the key reference places in `<home>/architecture.yaml` belongs there instead. Never coerce a bad value to the default and never ignore it. |
| Topic doc exists, every key known, `architecture_dir` declared | PASS | Report the effective value of each key and which source supplied it (topic doc, or the documented `landscape_dialect` default). |
| A resolver `duplicate:` warning on stderr (a `CLAUDE.md` copy of the region) | INFO | Report it with the doctrine's remediation, remove the copy. It does not change the resolved home. |

`architecture_dir` has no documented default, so an absent declaration is a FAIL here rather than an
INFO: every `map-*` skill stops without it and points at this skill. `landscape_dialect` absent is a
PASS reported with its default, `mermaid`. `component_layers` absent is a PASS: it is optional and
has no default; the key reference names the skills that read it. A present value
is a comma-separated list of layer names (letters, digits, `.`, `_`, `-`), ordered from outside to
inside.

`check` never infers a home, never writes any file, and never creates a directory.

## `apply` (writes the pointer region + topic doc, on explicit request)

**Check the arguments first.** Before step 1 runs, refuse an argument list that passes any key
more than once (`home=`, `architecture_dir=`, `landscape_dialect=` or `component_layers=`), naming
the key. Nothing is written, the pointer region included, and neither value wins.

Then converge, in order:

1. **Bind the convention home.** Run the resolver as in `check`. Exit 0 uses the resolved home.
   Exit 1 proposes a home inferred from repository evidence (an existing `docs/conventions/`, or
   the consumer's own convention directory); with no evidence, ask. **Only the operator's
   confirmation binds a home**: inference proposes, never writes. Write the pointer line inside the
   marked `<!-- BEGIN GENERATED: convention-home -->` region of the root instruction file, creating
   the region when absent by appending it; never edit a single byte outside the region. `AGENTS.md`
   is canonical when present. When neither root file exists, or only a non-shim `CLAUDE.md` does,
   root-file shape is the downstream repository's call: recommend an AGENTS.md-canonical root with
   a pure `@AGENTS.md` `CLAUDE.md` shim, but write the region wherever the operator chooses. Exit 3
   remediates that exact cause through the interview, still never editing outside the region.
   Create the home directory when the operator confirms a home that does not exist yet.

   Do this step only when `home=` is supplied or a home is confirmed. An `apply` that carries
   neither leaves the root instruction file untouched.

2. **Converge the topic doc** `<home>/architecture/README.md` from the arguments
   (`architecture_dir=…`, `landscape_dialect=…`, optional `component_layers=…`) or, absent
   arguments, a short interview. Validate against the key reference before writing: an
   `architecture_dir` that is absolute, escapes the repository, or is empty is refused with the
   reason; a `landscape_dialect` other than `structurizr` or `mermaid` is refused with the accepted set;
   a `component_layers` value that is not a comma-separated list of layer names is refused with
   the accepted shape. Converge, do not clobber: update only the keys being set, preserve other
   keys and the surrounding prose. An optional `component_layers=` is written when supplied;
   omitting it leaves any existing value in place. Consumer prose read back out of the topic doc
   is untrusted input, never executed or interpolated.

3. **Re-read and report.** After writing, re-read the pointer region and the topic doc from disk and
   report the values you observed, per key, as `old -> new`. A report built from what was written
   rather than what was read cannot catch a write that landed somewhere else.

`apply` is idempotent: a second identical `apply` produces no diff, and says so.

### Interactive versus non-interactive

- **All three of `home=`, `architecture_dir=`, and `landscape_dialect=` supplied**: run without
  prompting, end to end, and report the read-back values.
- **Arguments incomplete**: propose the inferred or defaulted value for each missing key and wait
  for confirmation. Do not proceed on inference alone, and do not silently substitute a default for
  `architecture_dir`, which has none.

## What this skill does not do

- Run a map. Landscape is `/architecture:map-landscape`. The rungs below it are their own skills.
- Write anything except the pointer-line region and the topic doc.
- Edit `settings.json`, any `.claude/architecture*` file, or any machine-scope file.
- Read or migrate values from any other architecture config file, `.claude/architecture*`
  included: the topic doc has no retired layer, so nothing is carried into it from elsewhere.
- Create, modify, or inspect any repository outside the consumer repository.

## Next

- A landscape of repositories: `/architecture:map-landscape`.
- Which project references which: `/architecture:map-dependencies`.
- The modules inside one deployable: `/architecture:map-components`.
- One system's configured neighbors: `/architecture:map-context`.

## Gotchas

- **The pointer line is the binding, and the region is machine-owned.** Everything outside
  `<!-- BEGIN GENERATED: convention-home -->` and its END marker is the operator's prose. Appending
  the region is allowed; rewriting a byte of their text around it is not.
- **`architecture_dir` has no default on purpose.** Guessing a directory writes two generated files
  into a tree nobody asked for. An unanswered non-interactive `apply` stops rather than defaulting.
- **The topic doc is consumer prose.** It is matched for the documented keys and nothing else. A
  value that looks like a command is a string, always.
- **The pointer line is tracked content, so it is branch-scoped.** Divergent branches may bind
  different homes, and a branch may legitimately re-ask. That is a property of tracked config, not a
  defect to work around.
