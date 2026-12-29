# select: which cases a change runs

`select` names the eval cases a branch's change affects and what running them costs, before any
run. It makes no model call. The change classes below are what it applies: a removed or changed
instruction word is a cut that runs the affected cases, and so is a meaning-flipping word
(`MEANING_FLIP_WORDS` in `scripts/no_run_text.py`) inserted into an existing line; other added
text runs nothing, and a case,
grader, prompt, fixture or scaffold change runs its own case and the cases that call it. Where the
repository records its own eval run policy, that policy decides what each line obliges.

An edit inside a SKILL.md `## Next`, `## Related` or `## See also` section runs nothing: those
sections name other skills for the person and change no tool call. Neither does renaming a routing
heading (Boundaries, Scope boundary, Siblings, Routing, Handoff, Composition, Integration, Workflow
position, What this skill does not do) to another of those names or to Next or Related.

A letter-case or emphasis edit in a skill, agent or reference Markdown file runs nothing: a hunk
whose words are the same once plain words are lowercased and `*` emphasis marks are dropped,
re-wrapped or not. Frontmatter lines, fenced code, code spans, straight or curly double-quoted text, link targets,
`<placeholders>`, `$` references, paths, flags, `_` marks and identifiers must stay byte for byte,
since a reader can copy or run them. A literal that wraps over lines protects each of its lines; an
all-capitals or capitalized name in plain text reads as a word, so check that edit by eye. Case files under the plugin's eval directory keep the rules above.

A layout-only edit of a `.json` file runs nothing: the file is strict JSON before and after the edit,
and the two differ only in whitespace outside strings. A changed value, key order, repeated key,
number or string spelling, comment, byte order mark, and an added, deleted or renamed file keep the
rules above. The rule compares the data, not what reads it: when a script or grader depends on the
line breaks of the file (`grep`, a patch, a line number in the expected answer), run the case yourself.

A comment-line deletion runs nothing anywhere: a hunk or eval case file whose only difference
deletes lines a comment fills in a code, YAML or shell file
(`#` in YAML, shell, Python, TOML and PowerShell; `//` and `/* */` in JS, TS, JSONC,
Go and C#; `#` or `;` opening a line of `.editorconfig`, where a later `#` is part of the value;
with no code before or after it; never markdown, whose HTML
comments a model can read, nor a line inside a shell heredoc or multi-line quoted string (`$'...'` included; a shell file whose quoting does not read cleanly gets no exemption), PowerShell here-string, YAML
block scalar, or triple-quoted or backtick string). A directive comment
(`//go:build`, `/// <reference`, `# shellcheck`, `# coding:` and the like), a
comment in a cgo file, a `/*` opener deleted without its `*/` and a PowerShell `#>` closer are
never deletable comments; a change with no hunks is never exempt; a plugin-wide file is always listed. A comment deletion under `evals/` runs its case, since the
model running the case may read it, except in an `.editorconfig` (editor settings, which cannot
change what the agent does) and unless the agent under test cannot see the file: the case's
`case.yaml` when no file of a case reaching it names its case folder, the evals folder or a folder
above, and no script under the evals folder that names `case.yaml` holds the deleted comment's text
or a quoted pattern matching it; or a `.sh` or `.bash` script a case's scaffold runs (`bash`, `sh`, `source` or `.`
with the script's path, optionally after `(cd <dir> &&`, or its `context.scaffold_script`) that no file of a case reaching it names,
or names any folder holding it (the evals folder and those above included) or a glob or unresolved path that could match it, in any other form, and that never reads its own source (`$0`, `BASH_SOURCE`
outside `$(dirname ...)` and outside an `awk`, `sed`, `grep` or `jq` program in single quotes, or its own name). Only these
forms are set aside: a top-level `plugins: [...]` entry
of `case.yaml` or `prompt.md` naming the suite's own plugin, a `(cd <dir> && bash <script> <args>)` run whose `<dir>` names nothing in or above the
suite, and `$0` inside a single-quoted `awk`, `sed`, `grep` or `jq` program. A line that prints the script's name or path still names it. A file that pipes into a shell,
runs a string (`eval`, `bash -c`, `trap`, `alias`) or sources a stream (`/dev/stdin`, `<(...)`, a here-string) gets no single-quote
reading. A case file that `cd`s or `pushd`es into the suite, or finds its own folder any other way than `$(dirname ...)` (`${0%/*}`,
`realpath "$0"`, `__file__`), makes the script visible, and a case script naming `case.yaml` makes `case.yaml`
visible. A trailing comment (a `#` comment
after code, the code left byte for byte) counts as a comment deletion in a shell file and in a `case.yaml`, there
only when the file parses the same without it; a `case.yaml` edit that drops one is never a description-only edit.
A `plugins/*/skills/*/evals/` file is not in the plugin's eval directory, so the agent can read it with the skill
and its comments get no hidden exemption. A heredoc or quoted-string line stays content.
A hunk with any other change keeps the rules above.

A `description` or `when_to_use` edit runs nothing when the old and new text are equal after two
removals: each routing clause (a `Not for`, `Skip` or `prefer` clause that names a `plugin:skill`)
and a skill token's change of form (`plugin:skill` against `/plugin:skill`; a token is a skill when it
has the slash or its plugin part names a repository plugin, so a different skill still counts).
A letter-case or emphasis edit of either runs nothing too. Any other wording change keeps the rule above.

A case that loads a sibling plugin (a `plugins` entry such as `../../../songwriting` that
`/evals:validate` passes) has that plugin in its session as fully as its own, so the sibling's
rules reach it: a bare skill name in the case (a `/skill` prompt or a tag) names a skill of either
plugin, and a `description` or `when_to_use` edit in the sibling treats a triggering or no-fire
case as one of the sibling's own. A case's `covers.txt` narrows only a change to its own plugin,
so a cut in the sibling runs the case whatever its `covers.txt` says. A skill or agent change in
the sibling also lists the case's `unread-graders:`. Such a case is listed under its own plugin,
usually as `suite-only:`.

## Run it

```bash
python3 "<skill-dir>/scripts/select-cases.py" <diff-base> [--json] [--repo <dir>]
```

`<skill-dir>` is the plugin-eval skill's directory.

`<diff-base>` is the branch's base, `origin/main` for a pull request. `--repo` names the checkout
when it is not the current directory. `--json` prints the same data as one object keyed by
plugin. Exit 0 on success, 2 when the repository or the diff base cannot be read.

## Read it

A diff that affects nothing prints `no affected cases`. Otherwise one block per affected plugin:

| Line | Meaning | What to do |
|---|---|---|
| `cases:` | Cases with at least one deterministic grader that this change must run | Pass the list as the run's case filter (an eval workflow with a `cases` input takes it as is) |
| `suite-only:` | Deterministic run-requiring cases of a plugin with no changed file under its `skills/`, `agents/`, `context/` or `evals/` (a case whose grader reads another plugin's changed skill, or a change to only the plugin's `reference/`), then the reason; a compare run refuses such a plugin; printed only where the repository's `.github/scripts/plugin-eval/compare-arms.sh` exists | Dispatch no compare run for them; merge first, then run them in a suite run on the default branch |
| `judged:` | Run-requiring cases whose graders are all judged | Run them where a judge grades them, and check that judge against labeled samples first |
| `run-after-merge:` | Triggering and no-fire cases of an additive-only `description` or `when_to_use` edit | Merge first, then run them on the default branch |
| `affected-no-run:` | Cases the change touches that the policy runs nothing for (added body text, scripts, samples) | Nothing; they are listed so the author sees them |
| `no-run-exempt:` | Skills whose `description` or `when_to_use` edit is routing-only or a letter-case or emphasis edit, then the reason; their triggering and no-fire cases are in `affected-no-run:` | Nothing |
| `uncovered:` | A changed skill or agent with no affected case, `plugin:skill(--flag,...)` for a flag-conditioned cut no case's prompt passes, or `plugin:skill(covers:...)` for a cut section no case's `covers.txt` reaches | Add a case with `/evals:design` |
| `plugin-wide:` | Hooks, `.mcp.json`, `plugin.json` or settings changed | No automatic run; judge whether a case should run |
| `unmapped:` | A changed file no rule maps to a case | Judge it by hand |
| `unread-graders:` | A Skill or Agent grader whose `input_match` names no skill the shared rule can read | Rewrite the grader so it names its skill, or check it by hand |
| `compare-refused:` | Each changed path of the plugin that the repository's `.github/scripts/plugin-eval/select-plugins.mjs` refuses, with its reason; printed only where that script exists and Node runs it | Dispatch no compare run; merge first, then run the cases in a suite run on the default branch |
| `added-text:` | Markdown files of an existing skill, reference folder or agent that gain words outside a cut, frontmatter and the Next, Related and See also sections, then what they owe; a new skill or agent is left out, since it ships with its own case | For each new instruction rule, link the observed failure behind it in the pull request or add a case that fails without it; added facts, pointers and examples owe nothing |
| `agent-runs:` | Each run-requiring case's runs times two arms, summed, `suite-only:` and `run-after-merge:` cases included | State it with the case list before dispatch |

A triggering or no-fire case is one that leaves the choice of skill to the model (its prompt does
not open with a `/plugin:skill` command) and checks a Skill call, or one tagged `triggering`,
`no-trigger` or `no-fire`. A `description` edit cannot change a case that invokes the skill by
name, so those cases are not selected for one.

A `SKILL.md` cut is flag-conditioned when every cut line, before and after the edit, sits in a
paragraph or list item that opens with "With `--flag`, ..." (several flags may be listed before
the comma). It selects only the skill's cases whose prompt passes one of those flags, alone or as
`--flag=value`; the skill's other cases go to `affected-no-run:`. Any other cut in the same skill
selects every case of the skill.

Which skill a case tests comes from the plugin's shared `case_skills.py` rule, the same rule
`/evals:validate` reads, so the two never disagree on a case.

## Sample-proven graders

A grader change runs its case, with one exception: a deterministic grader change that recorded
answers prove goes to `affected-no-run:`. All of these must hold, and any doubt keeps the run:

- The case's changed files are only `case.yaml` (its `graders` list), `graders/*.md`,
  `matchers.json` and `samples/*.json`. Nothing else in the plugin, or in a sibling plugin the case
  loads, changed outside other cases' folders. No other case reads the changed files, and no file
  of the case names them or shows them to the agent.
- Each changed grader is a `regex`, `tool_used` or `file_exists` grader, and only its `pattern`,
  `flags`, `match`, `input_match`, `min`, `max`, `path` or `exists` changed. A `regex` grader reads
  the last message or one file, not `trace`, `files` or `mock_calls`. A Skill or Agent grader still
  names the same skill or agent.
- `samples/<grader>.json` holds a must-pass and a must-fail answer, and every answer it held before
  under the same label.
- The old grader sorts at least one sample wrong. The new one sorts them all correctly, with no
  `/evals:validate` finding. Patterns run under `bun`, the JavaScript engine of the CLI, so without
  `bun` on PATH a changed pattern keeps the run.

## Section covers

A case directory may hold a `covers.txt` that names the skill text its graders guard: one
plugin-relative path under `skills/<skill>/` per line, optionally `#<heading text>` for one
Markdown section, `#` lines and blank lines ignored.

```text
skills/interview/SKILL.md#Step 2. Drive the rounds of ready questions
skills/interview/context/replies.md
```

A cut to a skill the list names a file of then selects the case only when it touches a listed
file or section; the case goes to `affected-no-run:` otherwise. A cut touches a section when it
lands inside it, in a section that encloses it, or in the own text of a section it sits under, so a
cut to a parent's opening text reaches every subsection. A cut in a `SKILL.md` title or preamble, a
whole-file `SKILL.md` cut (an added or deleted file, or a cut frontmatter key other than the
description), a cut to a skill the list names no file of, a cut outside `skills/<skill>/` (the
plugin's `reference/` or `context/`), an agent cut and a `description` cut still select the case. A
case with no `covers.txt`, one that does not parse, or one the change adds, edits or deletes keeps
the rules above, so a change cannot narrow the cases that judge its own cut. Editing only a
`covers.txt` runs nothing. Each cut section no case covers prints
`<plugin>:<skill>(covers:<path>#<heading>)` under `uncovered:`, even when another case covers a
different cut in the same change. The named section is the innermost one holding the cut, in the
`covers.txt` entry form. A cut in a spoke's title or preamble, or to a skill file that is not
Markdown, names no section and prints `<plugin>:<skill>(covers:<path>)`. A flag-conditioned cut no
passing case covers prints `<plugin>:<skill>(covers)`. `/evals:validate` fails an entry naming no
file or heading. The parser is the plugin's shared `case_covers.py`.

List the hub section that tells the agent to read each spoke you list: cutting that pointer stops
the spoke from loading.

## Before dispatch

State the `cases:` list and the `agent-runs:` count in the pull request, then start the run with
that list as its case filter. A list that exceeds one run's ceiling splits
across several dispatches; never drop a listed case to fit.
