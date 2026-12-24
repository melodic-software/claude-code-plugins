# Sources

The doctrine this skill enforces, with what each source contributes. Read the whole passage before
citing any of them: a fragment is easy to misread, and a quoted rule is not a scoped rule.

- Lauren Tan, pstack (MIT):
  [Comment Sicko](https://github.com/cursor/plugins/blob/main/pstack/agents/comment-sicko.md) and
  [no-comments](https://github.com/cursor/plugins/blob/main/pstack/skills/no-comments/SKILL.md), the
  rule of the default posture, `necessary`: only what is outside the codebase stays, a surprise in
  our own code is reshaped, and doubt deletes. The sources below serve the moves, the proofs and the
  opt-in `explanatory` posture.
- [Fowler, Comments smell, Refactoring 2nd ed. excerpt](https://www.informit.com/articles/article.aspx?p=2952392&seqNum=24),
  "refactor the code so that any comment becomes superfluous".
- [Fowler, refactoring catalog](https://refactoring.com/catalog/), the named dissolving moves.
- [Ousterhout, A Philosophy of Software Design vs Clean Code](https://github.com/johnousterhout/aposd-vs-clean-code),
  the class-C boundary under `explanatory`: implementation code only needs comments when the code is
  nonobvious.
- [Google eng-practices, comments explain *why*, not *what*](https://google.github.io/eng-practices/review/reviewer/looking-for.html).
- [Anthropic prompting best practices, Overeagerness](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/claude-prompting-best-practices#overeagerness).
  We read its comment line together with the
  anti-overengineering lines beside it: it authorizes the *removal* half of this skill and
  constrains the *refactoring* half. It is not blanket authority for either.
- [Ousterhout, A Philosophy of Software Design §12.6](https://web.stanford.edu/~ouster/cgi-bin/aposd2ndEdExtract.pdf),
  the 10-100x missing-versus-incorrect cost asymmetry behind the conservative tie-break of
  `explanatory`.
- [Kernighan & Pike, The Practice of Programming §1.6](https://archive.org/details/practiceofprogra0000kern),
  "Don't comment bad code, rewrite it", and the counterweight that comments legitimately "collect
  into one place information that is spread through the source".
- [Henney, Comment Only What The Code Cannot Say, ACCU Overload 28(157)](https://accu.org/journals/overload/28/157/henney_2796/),
  the stricter test (what the code *cannot* say, not merely what it does not say) and the second
  verb: a failing comment is "removed **or rewritten**". The class-C line budget rests on that verb.
- [Wayne, The Myth of Self-Documenting Code](https://buttondown.com/hillelwayne/archive/the-myth-of-self-documenting-code/),
  the negative-information and operational-information categories no encapsulated unit's code can carry.
- [Google Testing on the Toilet, To Comment or Not to Comment?](https://testing.googleblog.com/2017/07/code-health-to-comment-or-not-to-comment.html),
  the four-move dissolve ladder and the four keep-cases, stated as an operational checklist.
- Abdelsalam, Peitek, Bergum, Apel, *The Effect of Comments on Program Comprehension: An Eye-tracking
  Study*, Empirical Software Engineering, [doi:10.1007/s10664-025-10721-2](https://doi.org/10.1007/s10664-025-10721-2):
  comments moved comprehension performance from a 30% decrease to a 34% increase depending on the
  snippet, with no population-level effect. No blanket policy in either direction is empirically
  licensed, which is why every treatment here is per comment.

The census tools are listed in [tooling.md](tooling.md). These sources support the choice of inputs
and gates in `../../../scripts/rank-comment-targets.py`; its weights and exponents are our own.

- Nagappan and Ball, *Use of Relative Code Churn Measures to Predict System Defect Density*, ICSE
  2005: churn relative to size predicts defects far better than absolute churn (R² 0.81 against
  0.05), so churn per line weighs most.
- Shrikanth and Menzies, [Assessing Practitioner Beliefs about Software Defect Prediction](https://arxiv.org/abs/1912.10093),
  ICSE-SEIP 2020: the number of commits predicts defects only sporadically, so it is not an input. A
  small share of the lines from a file's owner has strong support, so owner diffusion is an input: 1
  minus the top author's share of the commits, our own proxy.
- Zimmermann and Nagappan, *Predicting Defects using Network Analysis on Dependency Graphs*, ICSE
  2008: dependencies find the code that developers call critical better than complexity does, so
  fan-in is an input.
- Muzammil, Ur Rehman, Kotti and Spinellis, [Source Code Hotspots](https://arxiv.org/abs/2602.13170),
  MSR 2026: administrative changes account for 53.6% of the hotspots, so changelogs, lockfiles, CI
  workflows and similar files are dropped before the ranking.
