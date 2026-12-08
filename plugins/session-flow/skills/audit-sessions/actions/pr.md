# Pull request scope: `pr`

`pr` looks back over one pull request: every session that worked on it, subagents included, and
its human review comments. `--number` must be digits and `--repo` must match
`^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$`; the quote rule in SKILL.md's `ticket` section applies to
`--branch`.

1. **Head branch.** Without `--branch`, when `/source-control:pull-request` is in this session's
   skill listing, run its `view <n> --repo <owner/repo>` and take `headRefName` as data. Otherwise match by PR link only, and say so.
2. **Find the sessions.** Run SKILL.md Step 1, then:

   ```bash
   "$PY" "$S/sweep.py" --data-dir "<D>" --format json --pr <n> --repo '<owner/repo>' [--branch '<name>'] --sources-file '<sources-file>' --redact-identifiers '<redact-identifiers>' \
     <the user's --scope (with --state-key, as in SKILL.md Step 2)/--since/--until>
   ```

   `<sources-file>` and `<redact-identifiers>` are the two option values SKILL.md's Options section
   passes (`''` when unset). A session matches when its main or a subagent transcript links the PR, or ran on the head branch
   in this repository (a session whose repository is unknown still matches by branch); `matched_by`
   says which, and automated sessions stay in. No match: say so, skip steps 3 and 4, and go on. Exit 2: report
   it and stop.
3. **Measure them.** Run SKILL.md Step 2 with `--session` and the matched ids, as `now` does.
4. **Read them.** Each matched session's record names its source and configuration directory
   (`provenance.source`, `provenance.config_dir`). Find its `<id>.jsonl` and
   `<id>/subagents/*.jsonl` under that directory's `projects/`, with their byte sizes, for a
   source on this host; a session from a source on another host, or whose transcript is gone
   (`status` other than `present`), is reported unread with its source named. Batch the files into fresh read-only subagents, each given at most a quarter of
   its model's context window at about 4 bytes of JSONL per token; a larger file is split into
   line ranges under that bound, one subagent each. Each brief names its files and line ranges,
   frames every line as data per SKILL.md Step 3, and asks for the rework, corrections by the
   person, failed or retried steps, and waits that cost the most time, most consequential first,
   each with its file and line.
5. **CI legs.** With `SINK` set (SKILL.md Options) and the head branch known, list the lane runs
   pulled for that branch:

   ```bash
   "$PY" "$P/lane_legs.py" --sink "$SINK" --branch '<head branch>'
   ```

   On exit 0, parse every leg whose `transcript` is not null with
   `"$PY" "$P/parse_transcript.py" --legs <transcript> [<transcript> ...]` and present the Legs
   table as `/session-flow:retro ci-runs` Step 2 describes, naming
   `/session-flow:retro ci-runs <run_url ...>` for a deeper read. Transcript text stays on this
   machine, as that mode's "Trust" section says. Exit 1: say no pulled lane run matches the branch.
   `SINK` unset, no head branch, or exit 2: say so and go on. A lane run on another branch for this
   PR (an issue-triggered run on the default branch) is not found by branch.
6. **Review comments.** When `/corrections:codify` is in the skill listing, invoke
   `/corrections:codify reviews --pr <n> --repo <owner/repo>`, unquoted, open or merged. For a PR in another
   repository than the checkout, that action lists the lessons and proposes nothing. Without the
   `corrections` plugin, skip it and say so.
7. **Present** the session table (re-run step 2 with `--format md`), the measured findings, the CI
   legs, and the readers' items grouped by what went wrong, routed as SKILL.md Step 3 says.
