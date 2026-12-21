# implementation

Prose for this repository's `implementation` plugin settings. The values live
in [`implementation.yaml`](implementation.yaml), read by
`/implementation:implement` and `/implementation:implement-dispatch`; keys,
layer order, and resolution rules live in
[`plugins/implementation/reference/config.md`](../../plugins/implementation/reference/config.md).

`verification: standard` keeps fresh-context completion verification enabled in
this repository while the shipped fallback default in
[`lib/read-verification.sh`](../../lib/read-verification.sh) remains `light`
for consuming repositories ([verification level](../contracts/verification-level/README.md)).
It pairs with
[`implementation:phase-verifier`](../../plugins/implementation/agents/phase-verifier.md)
pinned to `effort: medium` (holding the `>= medium` verifier effort floor).
Measured on `claude-opus-5-5` paired verification cases (`claude-code`
`2.1.353`, CI runs 50710772255 vs 50710774912; owner-approved in
[#21381](https://github.com/melodic-software/claude-code-plugins/issues/21381#issuecomment-7901382785)),
`medium` matched `high` on run pass rate (15/18 = 83.3%), beat `high` on score
(0.898 vs 0.833, +6.5pp), cut cost/pass by 24.4% ($0.59 vs $0.78), cut p50
turns by 46.7% (8 vs 15), and cut p50 latency by 32.8% (42.0s vs 62.5s).
