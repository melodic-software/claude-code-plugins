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
pinned to `effort: medium` (holding the `>= medium` verifier effort floor);
empirical sweep results, provenance, and recheck triggers live in
[effort-calibration.md](effort-calibration.md).
