const HEAD_REF = /^[A-Za-z0-9._/-]+$/;
const SHA = /^[0-9a-f]{40}$/;
const RUN_ID = /^[1-9][0-9]{0,19}$/;
const ACTIONS_BOT_ID = 41898282; // magic-id: allow GitHub platform github-actions[bot] user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)

const isPlainObject = (value) => typeof value === "object" && value !== null && !Array.isArray(value);

async function requireSucceededUpstreamJob({ github, repository, runId, attempt, jobName, readOrRefuse, Stop }) {
  const body = await readOrRefuse(
    github,
    `/repos/${repository}/actions/runs/${runId}/attempts/${attempt}/jobs?per_page=100`,
  );
  const jobs = Array.isArray(body?.jobs) ? body.jobs : [];
  const matched = jobs.filter(
    (job) =>
      typeof job?.name === "string" &&
      (job.name === jobName || job.name.startsWith(`${jobName} / `)),
  );
  const passed =
    matched.length > 0 &&
    matched.some((job) => job.status === "completed" && job.conclusion === "success") &&
    matched.every((job) => job.status === "completed" && (job.conclusion === "success" || job.conclusion === "skipped"));
  if (!passed) {
    throw new Stop("upstream-job-skipped");
  }
}

export async function checkTrustedWorkflowRun({
  github,
  repository,
  event,
  list,
  deniedIds,
  requireKind,
  lanesAppId,
  trustedWorkflowRunPath,
  trustedWorkflowRunJob = "",
  runId,
  runAttempt,
  helpers: { readOrRefuse, requireOnDefaultBranch, readRerunner, Stop, stopped },
}) {
  const defaultBranch = event.repository?.default_branch;
  const run = event.workflow_run;
  if (
    !trustedWorkflowRunPath ||
    !isPlainObject(run) ||
    !RUN_ID.test(String(run.id ?? "")) ||
    !Number.isInteger(run.run_attempt) ||
    run.run_attempt < 1 ||
    typeof defaultBranch !== "string" ||
    !HEAD_REF.test(defaultBranch) ||
    run.repository?.full_name !== repository ||
    run.head_repository?.full_name !== repository ||
    run.path !== trustedWorkflowRunPath ||
    run.head_branch !== defaultBranch ||
    run.conclusion !== "success" ||
    !SHA.test(run.head_sha ?? "")
  ) {
    throw new Stop("untrusted-actor");
  }
  const upstream = await readOrRefuse(github, `/repos/${repository}/actions/runs/${run.id}`);
  if (
    String(upstream.id) !== String(run.id) ||
    upstream.repository?.full_name !== repository ||
    upstream.head_repository?.full_name !== repository ||
    upstream.path !== trustedWorkflowRunPath ||
    upstream.head_branch !== defaultBranch ||
    upstream.head_sha !== run.head_sha ||
    upstream.run_attempt !== run.run_attempt ||
    upstream.conclusion !== "success"
  ) {
    throw new Stop("untrusted-actor");
  }
  if (trustedWorkflowRunJob !== "") {
    await requireSucceededUpstreamJob({
      github,
      repository,
      runId: String(run.id),
      attempt: run.run_attempt,
      jobName: trustedWorkflowRunJob,
      readOrRefuse,
      Stop,
    });
  }
  await requireOnDefaultBranch(github, repository, defaultBranch, upstream.head_sha, "untrusted-actor");
  const rerunnerId = await readRerunner(github, repository, runId, runAttempt);
  const pool = requireKind === "human" ? list.humans : list.ids;
  const firstAttemptTrusted =
    String(runAttempt) === "1" &&
    (list.ids.has(rerunnerId) || rerunnerId === ACTIONS_BOT_ID) &&
    !deniedIds.has(rerunnerId);
  const rerunTrusted =
    (pool.has(rerunnerId) || (lanesAppId !== null && rerunnerId === lanesAppId && list.ids.has(rerunnerId))) &&
    !deniedIds.has(rerunnerId);
  if (!firstAttemptTrusted && !rerunTrusted) {
    throw new Stop("untrusted-rerunner");
  }
  return { ...stopped("ok"), proceed: "true" };
}
