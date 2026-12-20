# confirm: verdict recording, manifest, and upstream references

Detail for Stage 2 step 7 of [SKILL.md](../SKILL.md).

## Record verdict flags

Record every final verdict (including a `NOT VERIFIED` from the Stage 1 gate; skip and state why if
the working tree was dirty; advisory, report non-zero exit) using the `confirm-verdict.sh record`
command from [SKILL.md](../SKILL.md):

- `--head <sha>`: from standalone `git rev-parse HEAD`.
- `--verdict '<verdict>'`: `CONFIRMED`, `NEEDS WORK`, or `NOT VERIFIED`.
- `--missing '<item>'` / `--partial '<item>'`: one flag per incomplete item.
- `--row '<criterion> | <files> | <test or check> | <result>'`: one `--row` per criterion in plan
  order, escaping any literal `|` as `\|` (see the dispatched mode's context file for criterion-row
  mapping).

## Assertion-only manifest

Write the assertion-only manifest to the topic's memory slice at `<memory_dir>/<slug>/verification/`
(default `.work/`, [`reference/artifact-protocol.md`](../../../reference/artifact-protocol.md) at
the plugin root; never committed; paste into the pull request or issue):

- Include all verdicts on head, `Capture:`, `Evidence loop:`, `verified_at_sha`, and
  `## Reproduction` commands.
- Exclude raw captures, machine-local paths, usernames, and credentials.
- Raw captures stay in `<memory_dir>/<slug>/scratch/` (default `.work/`), never committed.

## Upstream effort and advisor references

- Effort and substitution references:
  [frontmatter](https://code.claude.com/docs/en/skills#frontmatter-reference),
  [substitutions](https://code.claude.com/docs/en/skills#available-string-substitutions),
  [effort](https://code.claude.com/docs/en/model-config#choose-an-effort-level),
  [advisor](https://platform.claude.com/docs/en/agents-and-tools/tool-use/advisor-tool#model-compatibility)
- Recheck trigger: after Fable 5.2 / Opus 5.5 / Sonnet 5.5 / Haiku 5.5.
