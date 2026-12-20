---
bump: minor
---

### Changed

- `/session-flow:go-with-recommendations` now lets a bare accept approve purely restricting-only permission or rule changes (a new deny or block rule, a removed allow rule, or a narrower scope with no loosening mixed in) and any recommendation whose exact action and target the latest message named (retrying a previously refused action once in its plain documented shape outside an absence, and reporting a second refusal verbatim without workaround), while keeping hard stops on secret exposure, account compromise, unapproved billable cost, loosening or widening security controls (including mixed tightening and loosening), away-refused actions (`R<n>`), and unnamed refused actions.
- `brain-fried` output style now states explicit output-shape precedence: when a repository rule or skill defines a required output shape, that shape wins over the style's layout and two-option cap while keeping wording short and plain inside it.
