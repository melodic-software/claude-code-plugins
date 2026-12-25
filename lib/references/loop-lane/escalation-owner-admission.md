# Lane-judged PR holds

A session does not hold a pull request that a lane already judges (a Dependabot tier, the security
review lane's verdict), or ask the owner about it, on its own concern. It routes the concern to that
lane's owner as an issue, and labels the pull request only for a HIGH or CRITICAL risk it can
evidence (a published advisory or malicious-package report, a leaked secret, a compromised
publisher).
