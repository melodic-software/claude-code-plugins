# Alias binding and rate-limit windows: gaps

  *Note, 2026-11-09:* from Claude Code v2.1.321, `best` resolves to the same model as `opus`, so
  a frontier launch on `best` runs Opus. The binding stays `best` by owner decision (2026-11-09): lane dispatch already
  names `opus` while the Fable rung waits on the owner, so nothing a lane runs changes. Binding the
  frontier tier to `fable` is part of that same pending decision. Pointer:
  [Model aliases](https://code.claude.com/docs/en/model-config#model-aliases). As of: 2026-11-09.
  Recheck trigger: that table changing what `best` resolves to.

- **strong binds `opus`.** We bind the strong tier to `opus` because the models overview names the
  model it resolves to as the general starting point; raw capability order (Fable above Opus) does
  not decide the binding alone.
- **fast binds `sonnet`.** We bind the fast tier to `sonnet` for mechanical items whose output an
  objective check decides, where its speed and cost against the tiers above (see the models
  overview) pay. The tier has nothing to do with Claude Code's fast mode, a separate speed setting
  on the models its page lists. Pointer:
  [Speed up responses with fast mode](https://code.claude.com/docs/en/fast-mode) (the supported
  models sit in the page's opening).
- **`haiku` is admissible nowhere in these lanes today, and no tier binds it.** Four grounds, each
  our reading of the source it points at; the release figures behind them are in
  [docs/upstream/haiku-5-5-launch.md](../../upstream/haiku-5-5-launch.md):
  1. **Reviewer floor.** Lanes need a reviewer at least as capable as the executor it checks (the
     fixed rules above; see
     [advisor tool: model compatibility](https://platform.claude.com/docs/en/agents-and-tools/tool-use/advisor-tool#model-compatibility)).
     The launch benchmarks place Haiku 5.5 well below the models the strong and fast tiers bind, so
     a Haiku reviewer fails the floor against every tier's executor.
  2. **Early stop and unverified completion.** The prompting guide records Haiku 5.5 stopping
     early under a long agent prompt and reporting code changes done without running a check
     (see [prevent early stopping](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-haiku-5-5#prevent-early-stopping-in-long-agent-prompts)
     and [tell coding agents to verify](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-haiku-5-5#tell-coding-agents-to-verify-their-changes)).
     Unattended lanes rely on a worker finishing and checking its own work.
  3. **Over-refusal.** The system card reports Haiku 5.5 over-refusing more than any other model
     it tested in its automated agentic behavioral audit
     ([system card](https://www.anthropic.com/claude-haiku-5-5-system-card), section 6.2.2). A
     lane cannot tell a refusal from a stall without a human.
  4. **Provider alias.** `haiku` resolves to Haiku 5.5 only on the Anthropic API and to Haiku 4.5 on
     the other providers (see [Model aliases](https://code.claude.com/docs/en/model-config#model-aliases)),
     so one binding would not mean one model across operators.
  - **As of:** 2026-10-10.
  - **Recheck trigger:** a Haiku role passes this repository's routing eval
    ([#6901](https://github.com/melodic-software/claude-code-plugins/issues/6901)), a revised
    Haiku 5.5 system card, a change to either prompting-guide section, or Haiku 4.5 retiring.

**Known gaps carried with the binding.** No lane detects either of these today, so each is recorded
here rather than left as an unstated assumption:
