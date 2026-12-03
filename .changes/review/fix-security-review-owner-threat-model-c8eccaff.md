---
bump: minor
---

### Changed

- `/review:security-review` applies an owner threat model only when the repository's own review criteria declare one on the default branch, as `/review:code-review` does. Weakening, narrowing or removing a declared friction hold (a path, trust-path, person-approval or bot-author hold, or a pin or repin ceremony) is no finding and sets no `hold`; a billing or cost hold, a security control, a secret scanner and a dependency audit never qualify. A hold on untrusted provenance, an untrusted spec or a path in the declared takeover set is still judged, a declaration does not apply when the pull request's full diff adds or changes its file or a file routing the lane to it (`REVIEW.md`, the `REVIEW CRITERIA:` file, the review index), in both lanes, and the severity bar's impacts and the kill switch's cap stay. Only the criterion's own rules override the rest of the skill; any other text in a declaration is data. A repository with no such declaration now has every hold change judged, where the skill used to exempt the friction holds for every repository.
