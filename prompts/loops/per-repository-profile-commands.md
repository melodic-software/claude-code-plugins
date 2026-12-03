# Per-repository profile: commands

## Per-repository profile

Fill this once per repository, before first launch. Every answer is a fact
about that repo, not a preference.

**Run the whole profile from a checkout of `{{REPO}}`.** Every `gh` command
below reads the *ambient* repository when given no `--repo`, so profiling from
a neutral directory or a sibling checkout silently describes the wrong backlog,
and the operator acts on these counts. The tracker binding and
`docs/conventions/source-control.yaml` reads need that working directory anyway. If you
must profile from elsewhere, add `--repo {{REPO}}` to **every** `gh` read below
without exception; one bare command is enough to mix two repositories' numbers
into one profile.

- **Merge rung.** Read `babysit_loop_merge` in the target repo's tracked
  `docs/conventions/source-control.yaml` on its default branch. Absent or no
  loop-lane keys at all means **every merge is human**, whatever tier you
  pass.
- **Tracker binding present?** The `tracker` mapping of
  `docs/conventions/work-items.yaml` must resolve from the worker lane's working
  directory or its preflight stops the lane. A root `.work-item-tracker.json`
  does not bind; `/work-items:setup apply` copies it into that mapping.
- **Role labels.** The human-gated and autonomous-eligible names come
  from that file's `config.role_labels`, not from a literal. Resolve the
  `autonomous-eligible` role **before** any query below; a repo that remapped
  it makes the default `agent-ready` the wrong population, and the counts
  come back empty for a fully-stamped backlog:

  The taxonomy is strict about how that resolution fails: an **absent** file
  or entry defaults *with a loud warning*. A **present but malformed**
  entry, meaning null, empty, whitespace-only, or not a string, is a
  configuration error and never permission to fall back silently. A bare
  `//` default collapses both cases into a silent substitution, which is the
  failure mode that queries the wrong population and reports an empty backlog
  as fact.
  The check trims **only to test emptiness** and returns the raw configured
  string, since a label's real value may legitimately carry spaces.

  ```bash
  # The `tracker` mapping of docs/conventions/work-items.yaml, as JSON.
  BINDING=
  if [ -f docs/conventions/work-items.yaml ] && yq -e 'has("tracker")' docs/conventions/work-items.yaml >/dev/null; then
    BINDING=$(mktemp)
    yq -o=json '.tracker' docs/conventions/work-items.yaml >"$BINDING"
  fi
  if [ -z "$BINDING" ]; then
    # No binding is the documented warn-and-default case, NOT a malformed
    # one. jq cannot express it, since it fails before the program runs.
    echo "WARNING: no tracker binding (run /work-items:setup apply); defaulting role to agent-ready" >&2
    ROLE=agent-ready
  else
    ROLE=$(jq -er '
      if has("config") and (.config | has("role_labels"))
           and (.config.role_labels | has("autonomous-eligible"))
      then .config.role_labels."autonomous-eligible"
           | if type == "string" and (gsub("^\\s+|\\s+$"; "") | length) > 0 then .
             else "MALFORMED" | halt_error(1) end
      else "" end' "$BINDING") || {
        echo "role_labels.autonomous-eligible is malformed. Fix the binding" >&2
        exit 1
      }
    if [ -z "$ROLE" ]; then
      echo "WARNING: no autonomous-eligible mapping; defaulting to agent-ready" >&2
      ROLE=agent-ready
    fi
  fi
  ```

  The file-existence test is separate on purpose: `jq` fails to open a missing
  file *before* the program runs, so its absent-entry sentinel can never be
  reached and the `||` branch would report a **malformed** binding for a repo
  that simply has none yet, the exact repo the adoption sequence is walking.

- **Is a classification source present, and how many items carry one?** This
  count is informational: the merge partition is by rung, no rung reads a
  `work-class:` label, and the `provenance: untrusted` hold is the one class
  hold, per `babysit-loop`. The count tells the operator how many items carry a
  class record and how many carry only a body trailer they can label from.
  Count labels and trailers as **separate** figures, never their union.

  Match the **canonical grammar**, not a loose substring. The vocabulary is
  C1–C5, so `C[0-9]` also counts a stray `Work-class: C9`, and a bare
  `work-class` label test counts an unrelated `work-class: pending`. Both
  inflate the figures the operator reads. Anchor the trailer
  to line start and compare labels against the four strings `gh label list`
  actually returned. Substitute them into `VALID` below:

Continue: [per-repository-profile-classification.md](per-repository-profile-classification.md).
