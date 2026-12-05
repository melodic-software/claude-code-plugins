# Research: issue #21116, harness-ops changelog v2.1.337 handoff review

## Scope and limits
- Read-only research. The staged context is `.factory-context/context.json`.
- The schema `packages/factory-core/src/slices/dossier/dossier-research.schema.json` and its directory were not found. This output follows the tool's schema instead.
- I spot-checked only a few owner files. I did not read the upstream changelog or docs (no network access in this lane), and I did not verify the other 6 items' files.
- The issue's own text is the source for the Claude Code claims below. I did not check them against upstream.

## Findings by item

### Unverified corrections (#21088, #21089, #21091, #21092)
- `plugins/source-control/skills/worktree/reference/gather-block.md:33` records an owner decision (#5673) and a probe (#6067). It says "The upstream pages do not document path-word matching". The correction therefore rests on the changelog alone.
- `plugins/harness-ops/skills/plugins/context/scope-semantics.md:353-378` still frames `/reload-plugins` as the way to activate changes. Per the issue, the 2.1.337 changelog contradicts this and the docs still say to reload (docs-lag).
- Options:
  - **A. Correct now from the changelog.** This is fast, but the claim stays unverified. The repo's own "As of" convention marks such claims for recheck.
  - **B. Run a live probe on 2.1.337 first.** This is slower but verifiable. The repo already probes the installed binary, for example `plugins/planning/skills/plan/reference/native-plan.md:9`.
  - **C. Correct with an explicit "changelog-only, docs lag" caveat and a recheck trigger.** This is a middle path.
- Recommendation: C, upgraded to B where a probe is cheap.

### Adopt items (#21090, #21093, #21094)
- `docs/contracts/invocation-context/README.md:22-33` is dated 2026-09-28 against 2.1.282. It states that fork backgrounding defaults to true from v2.1.218. The skills frontmatter reference still says `background` only applies with `context: fork`.
- Adopting is an owner decision. Per the handoff reasons, all three should wait for a probe.
- Verification criteria:
  - Run the behavior on 2.1.337.
  - Record the result with an "As of" date and a recheck trigger.
  - Do not adopt while the docs contradict the changelog without a probe on record.

### Too-large item (#21095)
- `docs/contracts/hook-config-delivery/README.md` is a repository contract that sits outside any one plugin.
- Recommendation: split it into its own owned issue and do not fold it into this batch.

### Security-flagged items (#21096, #21097)
- #21096: `plugins/harness-ops/skills/control-claude-code/SKILL.md` masks identity values (email, organization, login method) on captured screens.
- #21097: `plugins/education/skills/teach/context/lessons.md` has an artifact privacy misstatement. `artifacts#create-an-artifact` still says "private until shared".
- Constraint: a privacy misstatement can mislead users into oversharing. Keep the conservative wording until verified, and require a human reviewer.
- Do not loosen masking on the strength of a changelog line alone.

## Trade-off summary
| Approach | Speed | Risk |
|---|---|---|
| Correct from the changelog | Fast | Unverified claims enter the docs |
| Probe first | Slow | Needs a live 2.1.337 session |
| Defer | None | Known drift stays |

## Verification criteria
- Each correction cites the changelog entry or a probe result, plus an "As of" date.
- Each adopt or correct decision links a follow-up issue or is closed with a reason.
- The security items get explicit human sign-off.

## Human gate
Every item needs an owner decision, so this issue needs a human. Apply the repository's human-gated label.
