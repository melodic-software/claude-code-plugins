# Dependabot pull requests: tiers

No Dependabot pull request waits on a human
([ADR 0073](../../../adr/0073-merge-dependabot-pull-requests-in-the-pr-merge-lane.md)), except a major
update, an unreadable version or disagreeing sources under `merge.dependabot.majors: hold`
(below). This repository sets `review`, so the review verdict decides those too (owner
direction 2026-10-24). The pr-merge
lane is the one merge authority for both tiers. It lists Dependabot's open pull requests beside
its own and judges each as its own class, in place of the eligibility above. Both lanes sort by
the same rules (`babysit_dependabot.py` here, `dependency-classify.mjs` in pr-unblock):

- **Tier `auto`.** Every update is non-major: the first numeric version component does not change,
  and below 1.0 the second does not either. Every update on a `dependabot/github_actions/...`
  branch comes from the `actions`, `github` or `anthropics` publisher. A pull request whose every
  update the standards Dependabot policy's `fastTrack.own` names (this organization's own
  releases, `*` matching any run of characters) skips the publisher rule, and below 1.0 only its
  first component counts, as ci-workflows' automerge-dependabot gate reads it. pr-unblock reads
  the policy at the base; pr-merge reads it at the base and at the default branch head, and
  both copies must name every update. The newest `ci-status` run
  on the head is not red (`failure`, `cancelled`, `timed_out`, `action_required`,
  `startup_failure`). The updates come from the `updated-dependencies` metadata in Dependabot's
  verified commit when it is there, and from the title (`bump <name> from <a> to <b>`) or a
  group's body `Updates` lines otherwise. A metadata entry with no `update-type` (a security
  update writes none) takes its jump from the same verified commit's subject when that subject
  opens with `Bump <name> from <a> to <b>` for that entry's name and version, never from the PR
  title. When both read, they must name the same dependencies and agree on which are major.

- **Tier `review`.** Anything else, including anything unreadable (a SHA version, an unparsed
  title), every update to a [review-only dependency](merge-risk-review-only-dependencies.md), a pull request
  carrying a lanes App commit, and an npm or pip update whose
  [registry provenance](merge-risk-registry-and-classifier.md) changed. The pr-unblock lane's review activity reviews it, and the pr-merge lane merges it only
  when the newest round marker the lanes App posted on it
  (`<!-- pr-unblock:review-dependency-round head=<sha> verdict=merge run=<id>-<attempt> -->`)
  names the current head with `verdict=merge`. A marker from any other author is ignored. The
  review's verdict job posts no merge marker on a pull request whose change to a workflow or
  action file is anything but a pin swap (each `uses:` line keeps its action path and moves from
  one full SHA to another or, for an official vendor's action (`VENDOR_ACTION_OWNERS`: `actions`,
  `github`, `dependabot`, `microsoft`, `azure`, `anthropics`, `openai`, any case), from one
  version tag `vN`, `vN.N` or `vN.N.N` to another, with only the trailing comment otherwise
  changing), and escalates `dependency-workflow-unpinned`. A `fix` verdict lands only when
  its commits change nothing but npm or pip manifest and lock files outside `.github/`, in a
  directory `.github/dependabot.yml` lists for that ecosystem, each modified in place as a regular
  `100644` file and changed only by a version (the **fix rule**: in `package.json` only an
  existing dependency entry's plain, bounded semver range (no `*` or lower bound alone), and one
  `allowScripts` key `@anthropic-ai/claude-code@<old>` renamed to `@anthropic-ai/claude-code@<v>`
  with its value kept, where `<v>` is the exact version the manifest pins in the commit before the fix and after it, never a manifest move with it, a name-only or
  wildcard key, or any other package's pin (`INSTALL_SCRIPT_PINS`); in a
  lock the same package keys as the Dependabot commit's lock, each entry's `resolved` exactly
  `https://registry.npmjs.org/<name>/-/<unscoped name>-<version>.tgz` for its own name (or
  alias `name`, which must be the Dependabot commit's) and version with a `sha512-` integrity, and no install-script change; in
  requirements only added `name==version` pins of projects the fix also unpins, and
  `--hash=sha256:` continuations); anything else keeps the fix off the
  branch and hands the pull request to a session builder. The verdict job posts no merge marker unless
  every commit is Dependabot's own or a commit that passes the fix rule,
  each arriving in its own author's push (**Pushes** below) (`dependency-fix-refused`, a
  `needs-session` stop: a session builder drops or rebuilds the commit, and the new head starts clean)
  ([pr-run-activity, "review-dependency"](../pr-run-activity.md)).
