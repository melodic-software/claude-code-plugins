# clean invocation forms: the two-form split

`/repo-hygiene:clean` carries two bundled-script invocation forms on purpose. Converting the
`context/*.md` files to a `${…}` token is not a fix.

## Paired form: `SKILL.md` + `allowed-tools`

`SKILL.md` and its `allowed-tools` frontmatter use the paired form:

- Body: direct, unquoted `${CLAUDE_SKILL_DIR}/scripts/<name>.sh`
- Rule: `Bash(${CLAUDE_SKILL_DIR}/scripts/<name>.sh:*)`

Keep the body command and its rule written with the same token and path, so each grant names the
command the body runs. The five grants for scripts that delete nothing (`resolve-clean-action.sh`,
`scan.sh`, `preflight.sh`, `git-branch-audit.sh`, `git-stash-audit.sh`) are fully paired through
this surface.

- **Pointer**: when changing either side of the pair, fetch
  [Available string substitutions](https://code.claude.com/docs/en/skills#available-string-substitutions)
  live.

## Interpreter-led form: bundled `context/*.md`

Every `context/*.md` file that runs a bundled script invokes it through the interpreter-led form:

```bash
bash <skill-dir>/scripts/<name>.sh
```

They load on demand when `SKILL.md` routes into a step and reach the model through the Read tool.
We never put a `${…}` token in them: we do not rely on one being substituted in a file read
through the Read tool (where Claude Code substitutes one is in the Available string substitutions
pointer above). They write the skill directory as
the `<skill-dir>` placeholder, which `SKILL.md`'s `## Spoke paths` section defines, and Claude puts
that path in before running the command.

## Commands a script runs itself

`clean-batch.sh --fleet` runs `ghq list -p` and `chezmoi source-path` inside the script. Claude
never issues them, so they need no `allowed-tools` grant, and `clean-batch.sh` stays ungranted
(it is a mutating script). Add a grant only for a command the skill body tells Claude to run.

## The rule

Keep `context/*.md` on the `<skill-dir>` placeholder form. A command the model takes from a
`context/*.md` does not match the paired `allowed-tools` rules and will prompt or fall to the
classifier. That is expected, because every granted script is also invoked from `SKILL.md`.

`scripts/allowed-tools-pairing.test.sh` (under `plugins/repo-hygiene/`) pins both halves: the paired contract on `SKILL.md`, and a
guard that `context/*.md` never carry a `${…}` token for a script path.

## The owner runs the destructive step

The guard denies every destructive command during a clean run, so the apply never runs as a model
tool call. After the confirmation gate, hand the user the exact command, fully resolved, to run
themselves: with the `!` prefix on the Bash tool, or without `!` in their own PowerShell session on
the PowerShell tool, then read its
output from the conversation. A `!` command runs directly, not as the model's tool call, and needs
no approval, so this guard does not see it. Never work around a deny with a
hand-rolled `rm` or another script.

- **Pointer**: what a `!` command does is in
  [Shell mode with `!` prefix](https://code.claude.com/docs/en/interactive-mode#shell-mode-with-prefix).
