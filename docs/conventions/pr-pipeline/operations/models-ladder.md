# Models: difficulty ladder

Lanes choose the model by difficulty along one ladder: Sonnet for mechanical work (the triage and
summary profiles), Opus at effort high for code (`code-fix`), Opus at effort xhigh
(`code-xhigh`) for a high-Complexity issue and fix-ci's one retry, and Fable above it. The Fable
rung is off: the schema admits neither `fable` nor `best` for `model` or `subagent-model`, so the
config reader rejects a profile naming either and no route, rung or Complexity reaches it. It
waits on an owner decision and a per-week Fable allowance for the lanes; the schema admits the two
values again when that allowance is set.
