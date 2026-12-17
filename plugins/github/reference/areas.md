# Area router

Maps a user's request onto the coverage areas this plugin serves. Areas are **arguments** to the
verb skills, never skills of their own. Routing rules:

- Match the user's words to the closest area key below (an invocation may name one, several, or,
  after an explicit confirm, all areas). Unknown phrasing: pick the nearest key and say which
  mapping was made; ask only when genuinely ambiguous.
- The **doc pointer** is a stable entry hub on `docs.github.com`, not the answer: resolve the
  exact current page live from that hub (or the site's own search) and pass it through the
  method ladder's fetch-integrity check before grounding on it. When a hub 404s or stops covering
  its area, resolve via the live docs search instead.
- **Primary**-tier areas get the deepest treatment: a dedicated method recipe under
  [`recipes/`](recipes/), linked from the row's tier cell. Consult it before auditing that area.
  Every other area rides the generic method ladder with this row as its entry intent.

| Area key | Tier | Intent (one line) | Doc entry pointer |
|---|---|---|---|
| `rulesets` | primary ([recipe](recipes/rulesets-repo-drift.md)) | Repo/org rulesets, immutable releases, and repo-settings drift: protection rules, bypass lists, release integrity, consistency across repos | <https://docs.github.com/en/repositories> |
| `custom-properties` | standard | Org custom properties: schema, required values, repo classification | <https://docs.github.com/en/organizations> |
| `billing` | primary ([recipe](recipes/billing.md)) | Billing and licensing: monitoring, budgets, alerts, usage, cost control | <https://docs.github.com/en/billing> |
| `security-model` | standard | Organization security model: org/repo roles, member privileges, base permissions | <https://docs.github.com/en/organizations> |
| `codespaces` | standard | Codespaces: org policies, machine types, spending, access | <https://docs.github.com/en/codespaces> |
| `cloud-sandboxes` | standard | Cloud sandboxes for agents: availability, policy, spend (no stable docs hub, so resolve live via docs search; recheck when docs.github.com gains a cloud-sandboxes hub) | <https://docs.github.com/en/search> |
| `projects-and-issues` | primary ([recipe](recipes/projects-and-issues.md)) | Projects, repository boards, native issue statuses, issue artifacts, issue links, issue types, fields, templates, and label archiving | <https://docs.github.com/en/issues> |
| `actions` | primary ([recipe](recipes/actions-policy.md)) | Actions policy: allowed actions/workflows, action lockfiles (`gh actions-lock`), agentic workflows (`gh aw`), event policies, runners, runner groups, custom images, caches, retention, OIDC | <https://docs.github.com/en/actions> |
| `pull-requests` | standard | Pull request experience & extensions: Pull Request Artifacts (`gh pr-artifact`), Stacked PRs (`gh stack`), PR batching (`gh combine` vs automated Dependabot auto-merge), and Event Streams (`gh event`) | <https://docs.github.com/en/pull-requests> |
| `webhooks` | standard | Webhooks: org/repo hooks, delivery health, secret hygiene, dead endpoints, and local forwarding (`gh webhook`) | <https://docs.github.com/en/webhooks> |
| `discussions` | standard | Discussions: enablement, categories, moderation posture | <https://docs.github.com/en/discussions> |
| `packages` | standard | Packages: registries, visibility, retention, access | <https://docs.github.com/en/packages> |
| `pages` | standard | Pages: enablement policy, custom domains, HTTPS enforcement | <https://docs.github.com/en/pages> |
| `hosted-compute-networking` | standard | Hosted compute networking: network configurations for hosted runners/compute | <https://docs.github.com/en/actions> |
| `authentication-security` | primary ([recipe](recipes/security-posture.md)) | Authentication security: 2FA requirements, SSO, session/credential policy | <https://docs.github.com/en/authentication> |
| `advanced-security` | primary ([recipe](recipes/security-posture.md)) | Advanced security: security configurations, global settings, public-repo CodeQL & Secret Scanning (including Actions logs), and `$0` private-repo spend boundaries | <https://docs.github.com/en/code-security> |
| `code-quality` | standard | Code quality: enablement and posture (evolving surface, so re-verify live) | <https://docs.github.com/en/code-security> |
| `deploy-keys` | standard | Deploy keys: inventory, read/write split, staleness | <https://docs.github.com/en/authentication> |
| `compliance` | standard | Compliance: reports and attestations access | <https://docs.github.com/en/organizations> |
| `verified-domains` | standard | Verified and approved domains: verification state, email policy coupling | <https://docs.github.com/en/organizations> |
| `secrets-and-variables` | standard | Secrets and variables across modalities (Actions, agents, Codespaces, Dependabot, private registries): inventory, scoping, staleness | <https://docs.github.com/en/actions> |
| `github-apps` | primary ([recipe](recipes/security-posture.md)) | GitHub Apps: installed apps, permissions creep, org app policy | <https://docs.github.com/en/apps> |
| `oauth-app-policy` | primary ([recipe](recipes/security-posture.md)) | OAuth app policy: access restrictions, approved apps | <https://docs.github.com/en/organizations> |
| `personal-access-tokens` | primary ([recipe](recipes/security-posture.md)) | Personal access tokens: org PAT settings, active tokens, pending requests | <https://docs.github.com/en/authentication> |
| `scheduled-reminders` | standard | Scheduled reminders: team/org reminder configuration | <https://docs.github.com/en/organizations> |
| `archive-logs` | standard | Archive logs: audit log and sponsorship log review/streaming posture | <https://docs.github.com/en/organizations> |
| `deleted-repositories` | standard | Deleted repositories: restorable inventory and retention window | <https://docs.github.com/en/repositories> |
| `developer-settings` | standard | Developer settings: owned OAuth Apps, GitHub Apps, publisher verification | <https://docs.github.com/en/apps> |
