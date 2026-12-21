# Owner threat model

A token or secret that could leak, an account that could be compromised, and anything that can
bill the owner stay findings at full severity in every lane; nothing in this file narrows them. It
narrows only ceremony that guards against the owner's own actors.

This repository's owner threat model, as the code-review and security-review lanes' "Owner threat
model" criteria read one. The owner's words, verbatim with date and source, are in
[When work stops for the owner](../contracts/loop-lane/README.md#when-work-stops-for-the-owner)
(standing direction sections 3 and 10) and on
[#20188](https://github.com/melodic-software/claude-code-plugins/issues/20188).

- Friction holds: weakening, narrowing or removing one is no finding and sets no hold. They are a
  path hold (a floor row or a hold-path entry only), a trust-path hold, a person-approval hold, a
  bot-author hold, and a pin or repin ceremony:
  [When work stops for the owner](../contracts/loop-lane/README.md#when-work-stops-for-the-owner),
  section 10. The code that evaluates holds, under `.github/scripts/pr-merge/`, and its tests are
  not a friction hold: a change there is judged in full.
- A hold on untrusted provenance or an untrusted spec is a security control the owner keeps, not a
  friction hold, and is judged as any merge hold is:
  [When work stops for the owner](../contracts/loop-lane/README.md#when-work-stops-for-the-owner),
  "Trust holds".
- Takeover set: a hold or hold path on these paths is never a friction hold. They guard a token, a
  secret, the lane trigger, the kill switch, who is trusted, or what untrusted text reaches a
  credentialed lane:
  [`check-trusted-trigger`](https://github.com/melodic-software/ci-workflows/blob/main/.github/actions/check-trusted-trigger/action.yml),
  [`check-kill-switch`](../../.github/actions/check-kill-switch/),
  [`request-lane-token`](https://github.com/melodic-software/ci-workflows/blob/main/.github/actions/request-lane-token/action.yml) and
  [`install-subprocess-isolation`](https://github.com/melodic-software/ci-workflows/blob/main/.github/actions/install-subprocess-isolation/action.yml) (formerly `setup-runner-isolation`) under
  `.github/actions/`;
  [`stage-output.sh`](../../.github/scripts/upstream-apply-changelog/stage-output.sh) and
  [`verify-staged.sh`](../../.github/scripts/upstream-apply-changelog/verify-staged.sh) under
  `.github/scripts/upstream-apply-changelog/`; the
  trusted-actor list's reader [`trusted-actors.mjs`](../../.github/scripts/lib/trusted-actors.mjs)
  and any copy of the list under `.github/standards/trusted-actors/`; `CODEOWNERS`; and
  `.gitmodules` and any submodule (gitlink) entry, since a submodule brings outside code into the
  tree.
