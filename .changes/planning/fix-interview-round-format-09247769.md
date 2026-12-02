---
bump: patch
---

### Fixed

- `/planning:interview` reads the resolved lane's files and `question-shape.md` before the first
  question of any round, so a round the user asks for directly (round 2 of a started interview)
  keeps the round header, `Context:` blocks and recommendation shape.
- Interview rounds name a ledger code at every use, not only the first, and
  `check-round-codes.sh` now flags each later bare `Q<N>`, `C<N>`, `F<N>` or `S<N>` in a question
  block; shorthand terms are still checked at first use.
- Each interview question's Context defines every term its title, recommendation and alternatives
  use, including a term another term's definition leans on, and a line resting on two answers cites
  each in full.
- A discovery question's title, the quality bar's included, lists no answers to pick from.
- The `interview-coded-terms-round-answerable` grader accepts the `Q<N> (<topic>):` question title
  the skill prints.
