# zizmor self-repository ignores

zizmor's [`self-repository`](https://docs.zizmor.sh/audits/) audit flags a workspace-relative
`uses: ./...`: it resolves against whatever the runner's workspace holds when the step runs, so a
step that cloned or copied an action earlier can change what loads, and GitHub counts only the
`uses: $/...` form as pinned. Every `# zizmor: ignore[self-repository]` here sits on a call the
`$/` form cannot express or gains nothing on, in one of these classes:

- A path the job checks out or copies at run time: `./.base/` (the default branch's tip, so a
  branch's own change to an action does not run), `./.lane-trusted/` and `./.lane-seal`. The
  workspace content at that path is the point, and the lane controls what lands there.
- A call in a job whose root checkout is already the live default-branch tip: the workspace and
  the pinned tree are the same commit.
- A job-level reusable-workflow call (`uses: ./.github/workflows/...`), which GitHub resolves from
  the calling commit.

Each ignore points here after `]` with `see docs/conventions/pr-pipeline/README.md#zizmor-self-repository-ignores`.
