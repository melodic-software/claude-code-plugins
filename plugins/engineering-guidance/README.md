# engineering-guidance

The mechanism for advisory engineering guidance: positions on principles, patterns, practices and
architectures that a team weighs while it designs, plans, builds and reviews. **This plugin ships
no guidance.** The guidance lives in the repositories that publish it, the org standards
repository and any repository a person subscribes to, and loads through the standards reader
(`scripts/org-standards.sh`, the `guidance` command and the fourth field of each `subscriptions`
line).

Guidance is advice. It sits below every standards layer, a standard wins a clash, and review cites
it only as an advisory finding, never a blocker:
[Guidance layer](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/standards/README.md#guidance-layer).

## Skills

| Skill | What it does |
|---|---|
| `/engineering-guidance:load` | Routes a problem, or named `area.topic` ids, to the guidance topics that fit and loads only those files |
| `/engineering-guidance:add` | Writes one position into its topic file in a guidance checkout the person names and opens a pull request there |
| `/engineering-guidance:check` | Checks a guidance dir: ids, index rows, topic-file shape and positions held in two files |

## Guidance layout

A repository publishes guidance by setting `guidance_dir` in its `docs/conventions/standards.yaml`.
`<guidance_dir>/README.md` is the index, one row per topic in a `| Surface | Applies when | File |`
table, each `Surface` an `area.topic` id. Each topic file holds positions only, as list items
under the stage headings they apply to, with no frontmatter.

## Check script

`scripts/check.mjs [<guidance dir>]` prints one finding per line,
`<file>:<line>: <rule>: <message>`, and exits 0 clean, 1 with findings, 2 on a usage error or an
unreadable dir. `--help` lists the options.
