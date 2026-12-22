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
The measured basis for that pin (figures, as-of date and recheck trigger) is
recorded once, in that agent's effort binding; owner-approved in
[#21381](https://github.com/melodic-software/claude-code-plugins/issues/21381#issuecomment-7901382785)
and re-verified on `claude-opus-5-6` (`2.1.354`, CI runs `50925797561` and
`50925807674`) in
[#21381 (5.6 re-sweep)](https://github.com/melodic-software/claude-code-plugins/issues/21381#issuecomment-7931196277).
