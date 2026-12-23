# Provider comparison

The full provider detail behind step 2 of the provider-binding interview in `SKILL.md`.
Read it when choosing or re-binding a provider; the skill's own list is the summary.

The seam's contract for each is `<plugin-root>/tools/work-item-tracker/CONTRACT.md`, and
each adapter carries its own README beside it. `github` and `local-markdown` are bundled under
`adapters/`; `jira`, `gitea`, and `linear` are seeds under `seeds/`, which step 4 copies into the
consuming repo.

## `github`: RECOMMENDED

Coordination over GitHub Issues via the ambient `gh` CLI. Full verb parity: reads, writes, the
claim/renew/release/reclaim lease protocol, native sub-items, and dependency edges. Needs no provider
config beyond the lease TTL.

**Verifying it at bind time.** Confirm `gh` is installed. The seam hard-errors at call time when
the binary is absent, and again on any path that uses the native sub-item/dependency surface when it
is older than 2.94 (CONTRACT.md "Prerequisites"; `get-item`, a `create-item` with no
`--parent`/`--blocked-by`, and the claim/renew/release/reclaim lease verbs are exempt).
Then confirm the checkout itself resolves:

```sh
gh repo view --json owner,name
```

That is the same derivation the adapter's repo-scope resolution makes for every repo-scoped verb.
Report the `owner/repo` it returns. **That one call is the operative test**: its success shows
this checkout resolves to a repository the seam can address, through the `gh` session the verbs
will use.

`gh auth status` is **not** the test. It is an account fact, not a repository one: a local-only or
non-GitHub checkout passes it and still has no repository for the seam to address. The gate is
about this repository, never the health of every account `gh` holds; what the command checks is
[`gh auth status`](https://cli.github.com/manual/gh_auth_status)'s to state. Run it to explain a
failure, never to gate the choice.

## `local-markdown`

The offline reference provider: one markdown file per item, **for single-worktree use rather than coordination**. The
store is working-tree files, so items, leases, and ids are branch- and worktree-confined.
Multi-session work needs a tracker-published spec on a coordination provider instead.

Requires `config.storage_dir` (no baked default; e.g. `.work-items`). See CONTRACT.md
"local-markdown adapter" and `adapters/local-markdown/README.md`.

## `jira`

Read/resolve-only against a Jira Cloud project set. **Consume-only**: no ticket creation, claim, or
mutation. Write verbs exit `6`. Selecting it does not enable `/work-items:work` or `track start`
(both need writes), an accepted gap.

Requires `config.jira` (`site`, non-empty `project_keys[]`, `auth_email`, `auth_env`) and `curl`.
The API token is referenced by env-var name only, never stored. Binding shape and the deferred
live-instance facts are CONTRACT.md's "jira adapter".

**Listing resolutions for the won't-do classification.** Call
`GET https://<site>/rest/api/3/resolution/search`, never the deprecated `GET /rest/api/3/resolution`,
and read every page. The path stays here because no adapter script makes this call and setup cannot
count on fetching Atlassian's page at run time; paging and response fields are that page's to state:
[Search resolutions](https://developer.atlassian.com/cloud/jira/platform/rest/v3/api-group-issue-resolutions/#api-rest-api-3-resolution-search-get).
Call it with the same Basic auth the adapter uses (`auth_email` plus the token from `auth_env`), and
write ids, never names, into `config.jira.resolutions`: admins can rename a resolution, and an id
survives that.

## `gitea`

Gitea / Forgejo is self-hostable and free, so it is the no-paid-tool option for solo developers.
Reads and creates issues and writes blocked-by dependency edges, including across repositories.

**No leases and no sub-items.** Gitea's issue has no parent field at all, and whether it arbitrates
concurrent assignment could not be settled without a live instance, so
`claim`/`renew-lease`/`release`/`reclaim`/`add-sub-item`/`list-sub-items` exit `6`. Practically: `/work-items:work`
cannot claim on it, and it is not a multi-agent coordination surface.

Requires `config.gitea` (`host`, non-empty `scopes[]` of `owner/repo`, `auth_env`) and `curl`;
the token is referenced by env-var name only, never stored. Optional `page_size`, `host_suffix`,
`allow_custom_domain`. See `seeds/gitea/README.md` for its provider notes and recorded
deferrals, **including that no live-instance conformance pass has been run**.

## `linear`

Linear, over its GraphQL API. **Verb parity with `github`, except `release`** (declared `false`; callers wait out the TTL): reads, writes, the
claim/renew/reclaim lease protocol, native sub-items, and dependency edges. Unlike
`gitea`, then, it *is* a coordination surface: `/work-items:work` can claim on it.

Issue numbering lives outside the repository, so GitHub's shared PR/issue numbering never
bites. Whether its free plan covers solo use is Linear's to state: [Linear pricing](https://linear.app/pricing).

Auth is a **personal API key**, referenced by env-var name only. That is the deliberate
posture for headless and cloud agents: the key is set once and read from the environment, with no
step a person must take during the session. The host is pinned to `.linear.app`.

Requires `config.linear` (`host`, non-empty `scopes[]` of `<workspace>/<TEAMKEY>`,
`auth_env`) and `curl`. Optional `done_state_types`, `page_size`, `host_suffix`,
`allow_custom_domain`. All scopes must share one workspace, because an API key reaches exactly
one.

See `seeds/linear/README.md` for its provider notes, its **documented deviation from
the lease protocol** (Linear's single assignee field forces comment-ordering
arbitration), and its recorded deferrals, **including that no live-workspace conformance
pass has been run**.

## Another provider

Supply the adapter consumer-local at
`<project root>/tools/work-item-tracker/adapters/<provider>/`
([`tracker-seam.md`](../../../reference/tracker-seam.md) "Project root").
The seam resolves consumer-local adapters ahead of the bundled pair, so a repo can add an unshipped
provider, or shadow a bundled one, without forking the plugin. Set `provider` to its name in the
binding.

`/work-items:onboard-adapter` (if enabled) generates one: interview, live-instance exploration, a
hardened security skeleton, an honest capability manifest, and the conformance binding, rather
than starting from a blank file.

## Config keys by provider

| Key | Required for | Meaning |
|---|---|---|
| `lease_ttl_hours` | every provider | Claim-lease lifetime in hours. RECOMMENDED `24`. |
| `storage_dir` | `local-markdown` | The item-store directory. |
| `github` | optional, `github` | `wont_do_labels` (label names, no default, matched case-insensitively): a closed blocker carrying one counts as won't-do whatever its close reason. Written by the "Won't-do classification" pass. |
| `jira` | `jira` | `site` (Cloud host), non-empty `project_keys[]`, `auth_email`, `auth_env` (env-var name holding the token). Optional `blocked_by_link_type` / `done_category_keys` override the deferred live-instance defaults; optional `resolutions` (`{"completed":[ids],"wont_do":[ids]}`, no default, absent = won't-do detection off) classifies resolution ids, written by the "Won't-do classification" pass. |
| `gitea` | `gitea` | `host` (bare hostname), non-empty `scopes[]` (each `owner/repo`, the declared read scope **and** the authorization boundary), `auth_env`. Optional `page_size` (default 50, which you lower if the instance sets `api.MAX_RESPONSE_ITEMS` below that), `host_suffix` (your own egress pin; Gitea is self-hosted, so there is no vendor-domain default), `allow_custom_domain`. |
| `linear` | `linear` | `host` (`api.linear.app`), non-empty `scopes[]` (each `<workspace>/<TEAMKEY>`, all sharing one workspace), `auth_env`. Optional `done_state_types` (which `WorkflowState.type` values count as closed; default `completed`/`canceled`/`duplicate`), `page_size`, `host_suffix`, `allow_custom_domain`. |

For any token: interview for the env-var **name**, and probe that the token resolves in-env at bind
time. Never store it. Per the operator secret-binding classification, a token's durable home is
the OS-native credential store, with the env var as the CI/headless fallback, never a plaintext
file.

**Secrets never go in the binding file**, because it is tracked in git. A provider needing an API token
references it by env-var name (or the repo's secret-store convention) from inside its adapter,
never as a literal. `github` needs none (ambient `gh`); `jira`, `gitea`, and `linear` reference theirs by
`auth_env` name.
