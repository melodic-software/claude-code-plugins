# unhobble: decide

`decide` resolves the open decisions an experiment leaves (a convention unit's default, a
consequential rule that needs a watch, a kept-or-retired call) without a new engine, script, or
manifest schema. It composes skills that are already there:

1. List the open decisions from the manifest and ledger, one line each.
2. Run `/discovery:research` (if enabled) once per decision and keep
   one memo per decision. When it is absent, say so and ask the operator each decision as a
   question instead; the steps below do not run.
3. Give each decision's memo to two blind decision agents that never see each other's answer.
4. Two agents that agree give a consensus: present it with the memo and stop for confirmation.
   Two that disagree return to the operator as a question that states both positions.

`decide` never mutates. A confirmed decision is applied by the phase that owns it.
