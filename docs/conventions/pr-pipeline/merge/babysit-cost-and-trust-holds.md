# The local babysit lane: cost and trust holds

- **Cost hold.** Cost is not a stop; only a real new charge is ([when work stops for the owner](../../../contracts/loop-lane/README.md#when-work-stops-for-the-owner)). A change
  that could start one (billed infrastructure or billed runner minutes) scores HIGH as
  `cost-review-required` in both lanes, whatever `high-path-floor` says and whatever an adopted
  author's own paths leave off the floor, and waits for a human like any other HIGH reason. It
  catches:
  - any changed Pulumi project or stack file (`Pulumi.yaml`, `Pulumi.*.yaml` and their `.yml`
    and `.json` forms, which
    [Pulumi reads too](https://github.com/pulumi/pulumi/blob/master/sdk/go/common/encoding/marshal.go)),
    `*.tf`, `*.tf.json`, `*.tfvars`, `*.tfvars.json`, `*.bicep` or `*.bicepparam` file, any ARM
    template under the names
    [Azure's quickstart samples use](https://github.com/Azure/azure-quickstart-templates/blob/master/1-CONTRIBUTION-GUIDE/README.md)
    (`azuredeploy.json`, `azuredeploy.*.json`, `*.azuredeploy.json`, `*.azuredeploy.*.json`), and
    any file under a directory that holds a Pulumi project file at the base. A base tree the gate
    cannot list whole holds every file;
  - a file renamed or copied into `.github/workflows/` or a `pr-pipeline.yaml` path from outside;
  - a runner value the workflow's head text gains over its base text, or an added inline
    `runs-on:` value: on a public repository only one that is not a free literal (GitHub's
    standard `ubuntu-*`, `windows-*` and `macos-*` labels, the self-hosted managed labels, or a
    list holding `self-hosted`), so an expression, a `group:` and a larger runner hold, since
    [GitHub bills larger runners even on public repositories](https://docs.github.com/en/billing/concepts/product-billing/github-actions);
    on any other repository every one, and any added `windows` or `macos` line. A `runs-on`
    expression that names a matrix key or an input (`${{ matrix.os }}`, `${{ inputs.runner }}`)
    counts each value that key or the input's `default:` and `options:` gain in the same file;
  - on a repository not known to be public, an added `cron:` key in any YAML or JSON spelling
    (a schedule runs billed minutes), a raised timeout as below, or an artifact
    `retention-days` the patch adds above every one it removes, or above GitHub's
    [90-day default](https://docs.github.com/en/organizations/managing-organization-settings/configuring-the-retention-period-for-github-actions-artifacts-and-logs-in-your-organization)
    when it removes none (storage past the free quota);
  - a workflow or pipeline file with no patch.

  Off a public repository, a raised timeout is a `timeout-minutes` or `leg-timeout-minutes`. In a
  workflow whose head text uses one of the model actions below, or could not be read, it is one
  the patch adds above every one it removes once equal values cancel, so a value removed and
  re-added on another job hides nothing, or one set to an expression. In a workflow whose head text uses a model action or a
  local `uses: ./` workflow or action, it is also, head text against base text at each job's key
  path (a step's timeouts compared among its job's steps), block or flow style, one raised, set
  to an expression, added above the highest number already at its path, a `timeout-minutes` set
  where none was above GitHub's
  [360-minute default](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax),
  or one removed from a job or step the head still has, so that default or the action's own
  applies. A `leg-timeout-minutes` set where none was is a cap, not a raise.

  Cost means only what can bill. Model usage under a subscription or prepaid credit does not, so
  a `--model` or `--max-turns` flag reports nothing; nor do hosted minutes or artifact storage on
  a public repository, so a `cron:` key, a raised timeout or a raised `retention-days` there
  reports nothing. Any `pr-pipeline.yaml` change is reported as the MEDIUM `cost-finding`, which
  never holds, except one whose added and removed lines are all blank, comment-only, or a
  `description:` or `title:` value, or that only edits trailing comments on the same lines in
  place. Flow style, quoted keys and new list items count.
