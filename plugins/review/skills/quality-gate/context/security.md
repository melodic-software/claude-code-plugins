# Security review mode

Delegates to this plugin's `security-reviewer` agent for a cross-ecosystem security audit. Use when changes touch authentication, authorization, data handling, API endpoints, or any code processing user input.

**Output schema:** the agent produces P1–P5 findings (severity, location, risk, fix, confidence). When rolling up into this skill's summary, fold P1/P2 → CRITICAL, P3 → IMPORTANT, P4/P5 → SUGGESTION (per `<plugin-root>/context/severity.md`).

## When to use

- Modifying authentication or authorization logic
- Adding or changing API endpoints
- Processing user input (HTTP requests, tool parameters, file paths)
- Adding new dependencies (known CVEs)
- Handling secrets, tokens, or connection strings
- Modifying CORS policies or error responses
- Any code processing PII

## How to invoke

Launch the `security-reviewer` agent with:

- **Scope**: the changed files and their security context
- **Focus**: specific concerns (e.g. "this handles user-uploaded file paths")
- **Input**: the review diff base (SKILL.md "Shared inputs") or specific file paths
- **Findings path**: per SKILL.md "Shared inputs" "Reviewer handback"; read the P1–P5 report from that file before folding it

Then check the return is complete. An incomplete return per `<plugin-root>/reference/reviewer-handback.md` "Incomplete reply" (a partial-marked result, no report, a missing or empty file, or a `Coverage:` line that is missing or reads `Coverage: in progress`) is a **partial gate**. Recover it once as that section says, by resuming the agent. If it is still partial, the verdict and the findings artifact say the gate is partial and name what was missed. Only `Coverage: all changed files reviewed` can be clean; a partial gate never reads as clean. `Coverage: none, change set unresolved` is the agent declining to grade an unresolved base: the gate returned no result, never clean, and the agent is not resumed.

The agent covers per-ecosystem injection/XSS/deserialization/path-traversal checks, the OWASP Top 10, security headers, and auth-specific checks (see the agent definition for the full baseline).

## Deep-scan escalation

Some asks outgrow a diff-scoped agent pass: a whole-repository audit, threat-model depth, or
independently verified findings with patch suggestions. For those, recommend the official Claude
Security plugin's `/claude-security` command instead of widening this mode. Presence-gated: route to it only
when its command appears in the skill listing; otherwise suggest enabling
`claude-security@claude-plugins-official`, installing it first if it is not installed. Jobs, prerequisites, and output contract are
upstream-owned. Do not restate them. Pointer: prerequisites at
[claude-security: prerequisites](https://code.claude.com/docs/en/claude-security#prerequisites),
installation at
[claude-security: install the plugin](https://code.claude.com/docs/en/claude-security#install-the-plugin),
what a scan does at
[claude-security: scan and fix your codebase](https://code.claude.com/docs/en/claude-security#scan-and-fix-your-codebase),
and its output at
[claude-security: read the scan results](https://code.claude.com/docs/en/claude-security#read-the-scan-results).

To reduce what an attacker can reach, or audit pre-auth reachability:
/claude-security:attack-surface-analysis (if enabled). Pointer:
[claude-security: analyze your attack surface](https://code.claude.com/docs/en/claude-security#analyze-your-attack-surface).

## After the review

- **CRITICAL findings**: fix immediately, no exceptions
- **Input validation gaps**: add validation at the boundary (entry point), not deep in the call stack
- **Secrets exposure**: rotate exposed secrets first, then fix the code
- **Dependency CVEs**: name the ecosystem's audit command for the implementer to run in their own checkout, never in the reviewed tree; update or pin
- **Static-analysis backstop**: when the project runs a security scanner, consider triggering it for urgent checks
