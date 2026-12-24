# Alias binding: excluded models and known gaps

- **`haiku` is admissible nowhere in these lanes today, so no lane uses the `fast` level.** Four grounds, each
  our reading of the source it points at; the release figures behind them are on
  the [launch page](https://www.anthropic.com/claude-haiku-5-5) and in the
  [system card](https://www.anthropic.com/claude-haiku-5-5-system-card):
  1. **Reviewer floor.** Lanes need a reviewer at least as capable as the executor it checks (the
     fixed rules in [capability-tiers.md](capability-tiers.md); see
     [advisor tool: model compatibility](https://platform.claude.com/docs/en/agents-and-tools/tool-use/advisor-tool#model-compatibility)).
     The launch benchmarks place Haiku 5.5 well below the models the strong and balanced tiers bind, so <!-- literal-ban: allow model-version false-positive: release-specific exclusion record names exact evaluated model version -->
     a Haiku reviewer fails the floor against every lane tier's executor.
  2. **Early stop and unverified completion.** The prompting guide records Haiku 5.5 stopping <!-- literal-ban: allow model-version false-positive: release-specific exclusion record names exact evaluated model version -->
     early under a long agent prompt and reporting code changes done without running a check
     (see [prevent early stopping](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-haiku-5-5#prevent-early-stopping-in-long-agent-prompts)
     and [tell coding agents to verify](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-haiku-5-5#tell-coding-agents-to-verify-their-changes)).
     Unattended lanes rely on a worker finishing and checking its own work.
  3. **Over-refusal.** The system card reports Haiku 5.5 over-refusing more than any other model <!-- literal-ban: allow model-version false-positive: release-specific exclusion record names exact evaluated model version -->
     it tested in its automated agentic behavioral audit
     ([system card](https://www.anthropic.com/claude-haiku-5-5-system-card), section 6.2.2). A
     lane cannot tell a refusal from a stall without a human.
  4. **Provider alias.** `haiku` resolves to Haiku 5.5 only on the Anthropic API and to Haiku 4.5 on <!-- literal-ban: allow model-version false-positive: release-specific provider alias discrepancy names exact model versions -->
     the other providers (see [Model aliases](https://code.claude.com/docs/en/model-config#model-aliases)),
     so one binding would not mean one model across operators.
  - **As of:** 2026-10-10.
  - **Recheck trigger:** a Haiku role passes this repository's routing eval
    ([#6901](https://github.com/melodic-software/claude-code-plugins/issues/6901)), a revised
    Haiku 5.5 system card, a change to either prompting-guide section, or Haiku 4.5 retiring. <!-- literal-ban: allow model-version false-positive: release-specific recheck trigger names exact evaluated model versions -->

**Known gaps carried with the binding.** No lane detects either of these today, so each is recorded
here rather than left as an unstated assumption:

- **Classifier fallback, on every tier.** A lane's tier can drop mid-run, or a cycle can stop on
  a refusal, with nothing in the lane noticing. Security work trips the classifiers most often,
  and frontier is the tier all security-surface work routes to, but the strong and balanced tiers
  carry the same gap.
- **Pointer:** for the fallback targets, the categories without one, and the provider setup, see
  [Automatic model fallback](https://code.claude.com/docs/en/model-config#automatic-model-fallback)
  and
  [Security research and biology workloads](https://code.claude.com/docs/en/model-config#security-research-and-biology-workloads).
- **Usage-credit consent, by launch shape.** We treat only a CI lane (`claude-code-action` or
  `claude -p`) as able to spend usage credits on Fable unasked. A local lane launches with
  `claude --bg` (`lane-launcher.sh`), so we treat a usage-credit stop there as a turn that ended
  with nothing spent, and check a stalled Fable local lane for one first; no lane detects it.
  Whether `--permission-prompts none` changes this for a `--bg` lane is UNVERIFIED.
- **Pointer:** when judging whether a lane can bill usage credits unasked, fetch
  [Fable and usage credits](https://code.claude.com/docs/en/model-config#fable-and-usage-credits)
  live.
- **Recheck trigger:** that section changes which session shapes hold or skip the consent prompt,
  or a lane changes its launch shape.
