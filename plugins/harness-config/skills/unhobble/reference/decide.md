# unhobble: decide

`decide` resolves the open decisions an experiment leaves (a convention unit's default, a
consequential rule that needs a watch, a kept-or-retired call) without a new engine, script, or
manifest schema. It composes skills that are already there:

1. List the open decisions from the manifest and ledger, one line each.
2. Run `/discovery:research` (if enabled) once per decision and keep
   one memo per decision. When it is absent, say so and ask the operator each decision as a
   question instead; the steps below do not run.
3. Present each memo with a recommendation, stating both sides where the evidence conflicts, and stop
   for the operator's decision.

`decide` never mutates. A confirmed decision is applied by the phase that owns it.
