# firecrawl update procedure

Read when running the update action. The update model, preservation invariants, and safety guarantees stay in `../SKILL.md` "Preservation rules" + "Safety"; this file holds the procedural detail (when to invoke, the modes, the full pipeline). Maintainer-facing: run in a working-tree checkout of this plugin, never against an installed marketplace copy.

## When to invoke

- When a scrape/search call fails with an unexpected flag rejection (command surface drifted)
- On a weekly-ish cadence: the `--check` mode detects drift without side effects
- When the upstream release notes mention a new command you want to use
- When the installed CLI is flagged at an older version by your environment tooling

## Modes

| Invocation | Effect |
|---|---|
| `/firecrawl:update --check` | Read-only drift report. Fetches upstream + npm metadata, compares against `upstream.md`. Prints CLI version delta, upstream SHA delta. **No mutations.** |
| `/firecrawl:update` | Full update pipeline with two approval gates |

`scripts/update.sh` exits under the shared drift-check contract:

| Exit | Meaning |
|---|---|
| 0 | No drift, or `--apply` or `--record-upstream` completed |
| 1 | Drift found in `--check` mode; nothing changed |
| 2 | Unverifiable: curl, jq, npm or a SHA-256 tool missing, a network failure, or a usage error; or `--apply` refused or unconfirmed, because npm's global bin does not hold the `firecrawl` command or the command does not report npm latest after the install |

## Pipeline (full update)

```text
1. Gather state    firecrawl --status           → current version, auth, credits
                   npm view firecrawl-cli version → latest published
                   curl upstream SKILL.md → run dir → SHA256
                   firecrawl --help → own mktemp file → current command surface
                   update.sh makes its own run directory with mktemp -d and
                   removes it when that script run exits, so keep each help
                   snapshot in a mktemp file of its own
2. Compare         version delta, upstream SHA vs upstream.md record
3. Report          one-pane summary — nothing mutated yet
4. [Gate 1]        prompt to proceed with npm install; when something else owns the
                   firecrawl command, update.sh refuses: update that owner's pin instead
                   a declined Gate 1 skips step 5 and still reaches steps 6 and 7
5. Execute npm     scripts/update.sh --apply: refuses behind another owner, otherwise runs
                   npm install -g firecrawl-cli@latest, requires npm latest after it,
                   runs firecrawl update --disable-auto (no background self-update), and
                   records the CLI version and rollback target in upstream.md, keeping the
                   recorded upstream SHA
                   firecrawl --status           → verify post-install
                   firecrawl --help → own mktemp file → new command surface
                   diff old vs new help, then delete both snapshot files
6. [Gate 2]        integrate upstream SKILL.md changes into ours
                   — small delta: inline-edit preserving the Preservation rules
                   — non-trivial delta: drive the rewrite with the skill-creator helper named
                     in ../SKILL.md, if enabled (passing the Preservation rules), otherwise
                     inline-edit
                   show proposed SKILL.md diff, prompt to apply
7. Finalize        scripts/update.sh --record-upstream, only after Gate 2 is done or there
                   was no content delta: it records the SHA and date and installs nothing
                   a declined Gate 2 records nothing, so --check keeps reporting the drift
                   run the repo's markdown + shell linters over the changed files
```
