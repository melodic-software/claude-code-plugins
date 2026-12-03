# Per-repository profile: surfaces

  **No filename is inert by convention, and `README.md` least of all.** In this
  repo `tools/work-item-tracker/adapters/github/README.md` is the GitHub
  adapter's operations reference: `reference/tracker-seam.md` routes every
  provider-specific operation to it, and `skills/work/SKILL.md` consults it
  for the open-linked-PR query. Editing it changes lane behavior. A blanket
  `README.md` exclusion would have let exactly that edit be stamped C2 and
  merged unattended, the same hole in a new coat.

  Subtract a path only after showing nothing loads it: no skill body, agent,
  or command references it by link, by bare `Read` directive, by glob, or by
  `${CLAUDE_PLUGIN_ROOT}`-relative path. That is a per-path proof, never a
  filename or directory-name rule. In an application repo the set may be
  genuinely empty. Prove that, do not assume it.
