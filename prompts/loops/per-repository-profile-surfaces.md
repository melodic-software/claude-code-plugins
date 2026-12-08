# Per-repository profile: surfaces

- **`{{RUNTIME_SURFACES}}`**: paths that look like documentation but are
  loaded by an agent at run time. This drives classification: a change to a
  runtime surface is never mechanical, so an under-listed value is a safety
  hole, not a cosmetic omission. It lets a behavioral change be stamped C2
  and merged unattended.

  **Define it fail-closed: every tracked `.md` in the repository is runtime
  until proven inert.** A forward derivation, grepping the skill bodies for
  what they load and then treating the results as the boundary, is tempting
  and is wrong twice over. It misses every load directive that is not a markdown link (bare
  `Read references/shared/*.md` lines, glob directives, paths built at run
  time), and any pattern that strips the originating file yields ambiguous
  bare names: `context/audit.md` alone names three different runtime files
  in this repo. A boundary that silently under-reports is worse than no
  boundary, because it reads as coverage.

  So invert it. **The whole tracked `.md` set is the boundary**; subtraction
  is per path and needs proof:

  ```bash
  git ls-files '*.md'
  ```

  **A plugin tree is not the outer edge.** Some of the most behavioral
  files sit outside it: `docs/conventions/source-control.yaml` supplies the merge
  rung this very profile reads, and a root `CLAUDE.md` (or `AGENTS.md`)
  supplies operating rules every agent loads. Start the boundary at
  `plugins/` and an issue changing either one is ordinary documentation,
  stamped C2 and merged unattended while it changes lane or agent behavior.

  **No filename is inert by convention, and `README.md` least of all.** In this
  repo `plugins/work-items/tools/work-item-tracker/adapters/github/README.md`
  is the GitHub adapter's operations reference: the plugin's
  `reference/tracker-seam.md` routes every provider-specific operation to
  it, and its `skills/work/SKILL.md` consults it
  for the open-linked-PR query. Editing it changes lane behavior. A blanket
  `README.md` exclusion would have let exactly that edit be stamped C2 and
  merged unattended, the same hole in a new coat.

  Subtract a path only after showing nothing loads it: no skill body, agent,
  or command references it by link, by bare `Read` directive, by glob, or by
  `${CLAUDE_PLUGIN_ROOT}`-relative path. That is a per-path proof, never a
  filename or directory-name rule. In an application repo the set may be
  genuinely empty. Prove that, do not assume it.
