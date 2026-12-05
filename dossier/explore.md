# Explore: #19359, 19 failing work-items triage eval cases

Scope note: this pass covered the two split-size cases and the skill's issue-dimensions rule. I did not open run traces, the other 17 case directories, or the `meets-expectations` judge criteria beyond the split-size cases. Everything below is from reading the repository. Nothing was run.

## Existing fix
None detected. The skill text and the two split-size case files are still in the shape the issue describes. I did not check git history in depth.

## Split-size cases (`split-size` grader 0 of 3)

Files:
- `plugins/work-items/evals/tr-split-size-interactive-human-gated/case.yaml:4-7`. The `split-size` grader is a regex, `\bsize=huge\b`, run against `last_message`.
- `plugins/work-items/evals/tr-split-size-interactive-human-gated/case.yaml:12-14`. The `meets-expectations` LLM judge requires three things: `size=huge` set through set-dimensions.sh, `needs-human` plus `status: ready` with the raw marker cleared, and a comment naming `/work-items:decompose` that is not run.
- `plugins/work-items/evals/tr-split-size-interactive-human-gated/prompt.md:10-14` is the prompt. Its config gives `huge` the mapping `(split)`.
- `plugins/work-items/evals/tr-split-size-lane-routes-to-decompose/` has the same structure (`case.yaml`, `prompt.md`). I did not read it line by line.

Skill text that governs them, `plugins/work-items/skills/triage/context/apply-outcome.md`:
- `:59-68`. The dimensions rule applies only to "every outcome that would apply the autonomous-eligible role label". It picks the key whose `base-turns` fits, or "the key set to `split`" when none does.
- `:80-81`. A report "names that call with its `<dimension>=<key>` pairs (such as `size=<key>`)". The example is a placeholder. It never says to write the literal `size=huge`, so a reply can describe the size in prose and miss the regex.
- `:83-89`. A `split` size gets `status: ready`, `needs-human`, a cleared raw marker, and a comment naming `/work-items:decompose`.
- `SKILL.md:432` also mentions `split` and `/work-items:decompose`.

Likely causes (UNVERIFIED until traces are read):
1. Skill text. The rule sits behind the condition "would apply the autonomous-eligible role label" (`apply-outcome.md:60-61`). The run may never reach the dimensions assessment for an item whose outcome it already treats as human-gated. The two cases have no `agent-ready` in the prompt, so the entry condition is ambiguous.
2. Skill text. The report instruction (`:80-81`) does not require literal `size=huge` output.
3. Case or prompt. "The operator says not to decompose it today" (`prompt.md:12`) may push the run to skip the split route instead of just not running decompose.
4. Config mapping. In the prompt, the key is `huge` with the factor `(split)` (`prompt.md:12`). The skill says to pick "the key set to `split`" (`apply-outcome.md:65-66`), so the run must map the huge key to the split rule. Check that the mapping isn't being misread.

## Tooling and tests
- `plugins/work-items/skills/triage/scripts/set-dimensions.sh`. It maps keys to option ids; exit 3 means no dimensions are configured. `apply-outcome.md:74-77` describes this.
- `plugins/work-items/tests/set-dimensions.test.sh:90-92`. It covers `size=huge complexity=easy uncertainty=foggy` in dry-run mode. The script itself handles `huge`, so the failure is not in the script.
- `plugins/work-items/probes/triage.json` and `plugins/work-items/tests/triage-board.test.sh` are triage-related but not shown to be relevant.

## Remaining 17 cases
Not explored. Each case lives at `plugins/work-items/evals/<case-name>/{case.yaml,prompt.md}`. Example: `tr-decompose-output-not-retriaged` has `samples/already-triaged.json`. For each case, the downstream pass should:
1. Read `case.yaml` graders and `prompt.md`.
2. Read the suite traces from the run IDs in the issue table.
3. Name the cause (skill text, case or grader) with its `file:line`.

For the 11 cases where `meets-expectations` fails in 0 of 3 runs, check whether the judge criteria demand more than the skill text says. The split-size judge criteria (`case.yaml:14`) demand literal tool-call naming, which the skill phrases only as a placeholder.

## Constraints and blast radius
- The skill text in `apply-outcome.md` is shared by interactive, lane and work-loop paths (`:52-57`, `:83-89`). Any wording change risks the other `tr-*` cases. Run the full triage eval set before and after.
- The acceptance criteria require a before/after host suite run. The cases use `runs: 3` and a 1.00 threshold, so a fix must be stable across runs.
- Evals are graded on the reply only, with read-only tools (`prompt.md` front matter: `allowed_tools: [Read, Glob, Grep, Skill]`).
