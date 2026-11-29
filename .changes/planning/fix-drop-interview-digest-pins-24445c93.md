---
bump: minor
---

### Removed

- `tests/interview-defenses.test.sh` no longer carries digest pins (section, frontmatter, file, eval-case and roster hashes), so editing the interview or audit-answers text no longer needs a re-pin. Its phrase and exact-line pins stay. `tests/repin.sh`, `scripts/repin-digests.sh`, `scripts/lib/pin-digests.sh` and their tests are removed, and no lane activity lists `repin-digests.sh` as a verify script.
