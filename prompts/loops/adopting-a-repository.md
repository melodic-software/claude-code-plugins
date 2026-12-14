# Adopting a new repository

1. Land `babysit_loop_*` keys in that repo's tracked
   `docs/conventions/source-control.yaml` on the default branch. Without this the
   merge lane runs and merges nothing.
2. **Make sure the `provenance: untrusted` label exists.** The merge
   partition is by rung, and the untrusted-provenance hold is its one class
   hold. That label is the hold's issue-side half: until it exists, triage
   cannot mark untrusted intake. No rung reads a `work-class:` label, so a
   repo without those labels merges exactly as one with them. Check from a
   checkout of the target or with an explicit `--repo`, for the same reason
   [per-repository-profile-commands.md](per-repository-profile-commands.md) states:
   `gh label list --repo <owner/name> --limit 200 | grep -i provenance`.
   Provision a missing label **never from a lane**: no lane creates labels,
   and discovery never implies write permission. Route by what the target
   repository declares, rather than assuming an owner:
   - **It declares a label-management source of truth** (a label-as-code repo,
     a documented process). Route the change there and keep every lane action
     read-only. Melodic repositories declare `github-iac`; that is this org's
     answer, not a portable one, so resolve the target's own declaration.
   - **It declares none.** Creating a label needs the user's explicit
     authorization plus the repository's documented contribution process. Ask;
     do not run `gh label create` on your own initiative.

   Where the repository also keeps `work-class:` labels as a class record,
   the members are aliases of the autonomy program's C1–C4 work classes,
   with the alias map single-sourced in the label declarations; C5 is
   marked with `provenance: untrusted`.
3. **Bind the tracker provider** if the repo has no tracker binding (a
   `tracker` mapping in `docs/conventions/work-items.yaml`) yet. Run `/work-items:setup apply`, or declare the binding by hand. The
   tracker seam hard-errors (exit 3) with no binding, so a lane launched
   before this stops on its first cycle rather than starting. The plugin bundles the
   adapters; the repo only declares which one it uses.
4. **Write a sibling filled profile** (`prompts/loops/loop-lane-profile-<repo>.md`) of that
   repository's variable values and launch notes (see
   [loop-lane-profile-claude-code-plugins.md](loop-lane-profile-claude-code-plugins.md)) rather
   than editing the shared templates.
5. Point one worker lane and one merge lane at it, on different machines.
