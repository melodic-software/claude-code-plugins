# Rate-limit windows

The lanes model subscription (Pro/Max) usage as two limits, one over the last five hours and one
over the week, and act only on the operable pause floor in
[rate-limits-binding-contract.md](rate-limits-binding-contract.md); the cap's scoping and limits are
not restated here.

- **Pointer**: for the subscription usage windows and caps, see the
  [Anthropic support article](https://support.claude.com/en/articles/11049741-what-is-the-max-plan).
- **As of**: 2026-07-23
- **Recheck trigger**: the support article changes the window structure, or a Claude Code release
  note changes the rate-limit fields the guard reads.
