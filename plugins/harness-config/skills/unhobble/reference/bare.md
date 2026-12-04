# unhobble: Phase 2, bare

Apply the confirmed strip plan:

- Tracked instruction files: per the plan's per-file (and, for mixed files, per-section)
  classification, `git rm` / `git mv` a file classified behavioral whole; for a mixed file,
  remove the behavioral sections and keep the convention sections in place or in an extracted
  retained file. A file classified `hybrid` operationalizes exactly like a mixed file, stripping the
  behavioral sections and keeping the policy residue in place or extracted. The classes differ in what
  the residue is (policy vs convention), not in the mechanics. One commit, message
  `experiment: strip instruction surfaces for unhobble baseline`, and that commit includes
  `.claude/unhobble/<experiment-id>/manifest.json` and `stumbles.md`, with `phase: bare`. The
  clean-tree check already ran in Phase 1, before those files existed; other uncommitted dirt still
  refuses this phase.
- The root instruction files, for a plan that strips them whole, go through
  [scripts/instruction-files.sh](../scripts/instruction-files.sh): `list <root>` reports which of
  `CLAUDE.md`, `CLAUDE.local.md`, `.claude/CLAUDE.md`, `AGENTS.md` and `.claude/AGENTS.md` are
  present, and `strip <root> <name>…` `git rm`s the ones the plan classified behavioral, printing
  what it moved, after checking every one of them is tracked and clean: `git rm` refuses an
  untracked file and a modified one alike, and either refusal mid-loop would leave the files ahead
  of it gone and the rest still loading. **An untracked instruction file, the ordinary case for
  `CLAUDE.local.md`, is not this helper's to strip**, since git holding the undo is what lets it
  remove anything at all. One the plan classified behavioral takes the same route as the settings
  entries below: back it up under
  `<plugin-data>/unhobble/<experiment-id>/backups/`, record the path and its restore in the
  manifest, and remove the working-tree file. The helper
  names it rather than stripping it, so the bare baseline is still
  reached, by the path that can actually restore it. **Name the files the plan approved.** A repository can hold
  a behavioral `CLAUDE.md` beside an `AGENTS.md` the plan classified `policy` or `convention` and
  chose to keep, and a strip of the whole list would delete the surface the plan said to retain;
  `--all` is there for the case where the plan did approve every one.
  **Both `AGENTS.md` names are strip candidates wherever the strip could make them live, and each
  is then classified like any other file.** Candidacy and classification are separate questions:
  candidacy asks whether removing the `CLAUDE.md` names would put this file in context, and
  classification asks what the file is. Neither is answered by "nothing appears to read it today",
  which is why Phase 1 must consider both names rather than passing over them: this strip removes
  the `CLAUDE.md` names, which can change whether a session reads an `AGENTS.md`, so a plan that
  passed over one can end the strip with an instruction surface still loading.
  **Pointer:** when deciding whether removing the `CLAUDE.md` names makes an `AGENTS.md` live,
  fetch [memory: when Claude Code reads AGENTS.md](https://code.claude.com/docs/en/memory#when-claude-code-reads-agents-md)
  live. **What candidacy is conditional on is whether the strip could make the
  file live at all.** Removing the `CLAUDE.md` names is what makes a session read an `AGENTS.md`,
  but only in a session where `AGENTS.md` support is available and the instruction-files mode reads
  one: where either condition is known to rule that out, the file stays unread after the strip, so stripping it changes nothing about the baseline being
  measured and only perturbs the other tools that read it. Leave it out of the candidate set only
  when a condition is known to rule it out **and** no `CLAUDE.md` imports or symlinks it; a merely
  unresolved condition keeps it, and so does a shim or import, since that import is itself a live
  path into context regardless of native support. The conditions are recorded in this
  plugin's [reference/agents-md-liveness.md](../../../reference/agents-md-liveness.md); read them there
  rather than restating them here. What the classification then says is binding on an `AGENTS.md`
  exactly as on a `CLAUDE.md`: one classified `policy` or `convention` is kept and never named to
  `strip`, and a mixed or `hybrid` one is split at section granularity, not handed to `strip`,
  which only moves whole files.
- Project-settings hook entries classified `behavioral`: back up the settings file to
  `<plugin-data>/unhobble/<experiment-id>/backups/`,
  remove the entries, record the exact JSON paths removed in the manifest. An entry classified
  `hybrid` is never removed whole: strip its behavioral surface through the hook's own kill switch
  or config where one exists, else leave it wired and record `unstripped-hybrid-hook` (observe
  phase notes the confound), per the plan's named split.
- Plugins classified `behavioral`: record the prior enabled set in the manifest, then write
  `"<plugin>@<marketplace>": false` into the committed project `.claude/settings.json`
  `enabledPlugins` map. Keep every key in byte order (`LC_ALL=C` sort), one per line, which is
  what the repository catalog-enablement gate checks (check-plugin-catalog-enablement, under
  the repository scripts directory); an explicit `false` passes that gate
  as a recorded opt-out. Record each key's prior project value (absent or `true`) in the
  manifest. Restore to that value: set `true` back where the project had `true`, and delete the
  key where the `false` was newly added over another scope's enablement.
  A plugin classified `hybrid` is kept whole, behavioral parts recorded as
  `unstripped-mixed-plugin` (label unchanged for manifest continuity). Within that kept plugin, a
  behavioral or hybrid hook may still be stripped when a per-hook kill switch exists (a
  `<hook>_enabled`-style userConfig option): record the option flipped and its prior value,
  restoring by flipping it back. No switch means the hook stays loaded:
  `unstripped-behavioral-hook` or `unstripped-hybrid-hook`, as before.
  We rely on a project-scope `false` overriding a user-scope `true` for the same
  `plugin@marketplace` key. **Pointer:** when deciding which scope's `enabledPlugins` value wins,
  fetch
  [settings reference: enabledPlugins](https://code.claude.com/docs/en/settings-reference#enabledplugins)
  live. Do not call an arm stripped until a fresh session's
  `claude plugin list --json` omits the plugin. One that is still listed is a confound; local or
  managed scope can still win.
- Print the "you are bare" summary: what a fresh session will now load, which plugins were
  disabled, which were kept as policy or tooling, which are `unstripped-mixed-plugin`, and how
  to restore everything (`readd` phase reads the manifest; `git` holds the files).

Start a **fresh session** after stripping. The current session already carries the old
instructions in context, so it cannot measure their absence.
