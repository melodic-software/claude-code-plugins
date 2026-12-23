# unhobble: Phase 1, snapshot

1. Verify a clean working tree; refuse to start on a dirty tree or on the default branch. Create or
   confirm a dedicated branch (suggest `experiment/unhobble-<model-version>`). When the session is
   pinned to a designated branch (a cloud session's assigned branch, or one the operator names), use
   it as the experiment branch instead of creating one, and record `branch_deviation` in the
   manifest naming that branch and the pin. The default-branch refusal still applies to it.
   **Clean here means no
   tracked modification and no unrelated untracked file.** An untracked instruction file from the
   `instruction-files.sh` list is admitted, and only that: it is the ordinary shape of a
   `CLAUDE.local.md`, it is what step 3 is about to classify, and a gate that read it as dirt would
   refuse every repository the manifest backup route at Phase 2 exists for. Admitting it is not
   waiving it: an untracked file the plan classifies behavioral goes through that route, never
   through the git helper, and one the plan keeps is left in place like any other kept surface.
2. Inventory the live project instruction surfaces (the same liveness discipline as
   `audit-instructions` Phase A, lighter: what actually loads in a session here, not what is merely
   on disk). Record line counts per surface.
3. Classify **every surface the strip plan will touch**: hooks, rules, instruction files
   (CLAUDE.md / CLAUDE.local.md / `.claude/CLAUDE.md`, `AGENTS.md` / `.claude/AGENTS.md`,
   `.claude/skills/`, `.claude/agents/`), and project-enabled
   plugins alike: `policy` (enforces team/safety policy regardless of model, so kept), `behavioral`
   (corrects or scaffolds model behavior, so stripped), `hybrid` (one unit carrying both, with the
   split named, trimmed and never removed whole), or `convention` (team conventions in git, the
   operator's call, default set by the oracle test below). For hook entries specifically, the
   classification rubric, covering mechanism vs class, the hybrid trim-not-delete rule, and the
   ground-truth-oracle carve-out (behavioral purpose with a non-derivable machine oracle is a
   keep), is owned by the marketplace's plugin-philosophy "Classifying a hook" section
   (<https://github.com/melodic-software/claude-code-plugins/blob/main/docs/plugin-philosophy.md>);
   read it there and apply it to hooks, never re-derive it. Non-hook surfaces (rules, instruction files,
   skills, agents, plugins) classify by the class definitions above; `hybrid` applies to any unit
   whose behavioral and policy surfaces can be split in place. Classification is per unit that
   Phase 2 acts on: a hook entry, a rule file, a skill, an agent, a plugin. A **mixed** instruction
   file, where a CLAUDE.md or an AGENTS.md carrying both convention sections and behavioral lines is
   the common case, is not classified whole: split it in the strip plan, naming which sections are stripped and
   which are preserved (extracted to a retained file or left in place), so the convention
   carve-out holds at section granularity rather than being deleted wholesale with the file. A
   **hybrid hook entry** gets the same treatment at its own granularity: the strip plan names the
   behavioral surface (an injected prose payload, a coaching string) and the policy residue (the
   gate, the finding relay), and strips only the former, via the hook's own kill switch or
   config where one exists, otherwise recorded as `unstripped-hybrid-hook` with the confound
   noted for the observe phase. Never remove a hybrid entry's wiring whole; that takes the policy
   residue down with the behavioral surface.

   **Convention units: the oracle test.** The default for a `convention` unit rests on the
   [instruction exception register](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/instruction-exception-register/README.md)
   and the ground-truth-oracle rule in the plugin-philosophy section linked above. No vendor page
   states a convention exemption, and the register's definition of "highly important areas" is this
   repository's own. Ask per unit what still checks the convention once its text is gone.
   **Gating oracle remains** (a CI check, hook, or ruleset that fails or blocks a violation and is
   not itself stripped): default strip the prose and keep the gate, classified `policy`; a stumble
   then shows as a gate failure to log. **Advisory oracle remains** (a linter warning or report that
   blocks nothing): default kept, since a violation passes and a silent ledger says nothing; strip
   only on the operator's explicit call, recorded in the manifest. **No oracle:** default kept, and
   removal is permanent only through a closed Deletion watch or a no-loss eval of that situation. A unit matching a register class is
   kept whatever the test says.

   **Product surfaces.** Record any unit under `plugins/<name>/` (a skill, agent, hook, command, or
   any shipped file) as `unstripped-product-surface` and never strip it, whatever its class. The
   reason is changelog-parity: `check-changelog-parity.sh`, in the repository scripts directory,
   pairs a plugin's shipped files with its version and CHANGELOG (or a changelog fragment for a
   plugin in fragment mode), and an experiment branch carries no product change (Gotchas, two
   hats). Only the repo's own session surfaces are strip candidates.

   **Plugins, every one enabled at any scope.** Inventory user, project, and local
   `enabledPlugins`, and the set `claude plugin list --json` reports enabled. Emit one row per
   plugin: id, scopes, the component types it ships, hook-wiring or not, class, and the Phase 2
   action. A plugin is hook-wiring when it declares hooks in any location the manifest reference
   names. **Pointer:** when deciding where a plugin declares hooks and which component types it can
   ship, fetch
   [plugin manifest reference: standard layout](https://code.claude.com/docs/en/plugins/manifest-reference#standard-layout)
   and [plugin manifest reference: hooks](https://code.claude.com/docs/en/plugins/manifest-reference#hooks)
   live.
   Classify each wired
   entry with the "Classifying a hook" rubric linked above; do not restate it and do not invent
   a second hook rubric. A plugin whose every component is policy (or behavioral with a
   non-derivable oracle) is kept, classified `policy`. One that carries such an entry beside a
   plainly behavioral component is `hybrid`: kept whole, recorded `unstripped-mixed-plugin`, with
   a per-hook kill switch still available when the plugin exposes one. One whose every component
   is behavioral is the overlay candidate. A plugin with no hook wiring is not
   automatically skill-only: inventory every component type the standard layout table lists. A
   component that runs code the model cannot reproduce itself (a server, an executable, a
   background process) gives the model a capability it cannot derive, so the plugin is
   `non-derivable`. Only then apply this rubric to its remaining components: `policy`
   when one encodes an invariant you would keep with a perfect model; `non-derivable` when one
   carries a machine fact or procedure the model cannot derive; `behavioral` when all are
   convenience the model can do without. `policy` and `non-derivable` stay. `behavioral` is the
   overlay candidate. When the components disagree (a policy or non-derivable component beside
   behavioral ones), the plugin is `hybrid`: kept whole and recorded `unstripped-mixed-plugin`,
   the same rule as for hook-wiring plugins. A plugin force-enabled by managed settings cannot be disabled from project
   scope; record it kept. Managed settings are never edited.
4. Write `manifest.json` and an empty `stumbles.md` under `.claude/unhobble/<experiment-id>/`
   with the Write or Edit tool. Do not write them with a shell redirect or a heredoc. Present the
   strip plan (what goes, what stays and why) and stop for confirmation. Do not commit yet: the
   strip commit carries both files.
