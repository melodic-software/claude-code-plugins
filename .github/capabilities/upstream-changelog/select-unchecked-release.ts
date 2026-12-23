import process from "node:process";
import { pathToFileURL } from "node:url";

import {
  FAILURE_STRIKE_LIMIT,
  RELEASE,
  api,
  validMainArtifacts,
} from "../../scripts/upstream-apply-changelog/upstream-apply-changelog.mjs";
import { appendGithubKeyValues } from "./github-io.ts";
import { NPM_LATEST_URL } from "./preflight.ts";

const FETCH_TIMEOUT_MS = 15_000;

export interface SelectDeps {
  readonly fetchImpl?: typeof fetch;
  readonly listArtifacts?: (path: string) => Promise<unknown>;
}

export interface Selection {
  readonly proceed: boolean;
  readonly release: string;
  readonly message: string;
}

async function latestRelease(fetchImpl: typeof fetch): Promise<string> {
  const response = await fetchImpl(NPM_LATEST_URL, {
    signal: AbortSignal.timeout(FETCH_TIMEOUT_MS),
  });
  if (!response.ok) {
    throw new Error(`npm answered ${String(response.status)} for the latest release`);
  }
  const { version } = (await response.json()) as { version?: unknown };
  return typeof version === "string" ? version : "";
}

export async function selectRelease(
  env: Readonly<Record<string, string | undefined>>,
  deps: SelectDeps = {},
): Promise<Selection> {
  const isManual = env.EVENT_NAME === "workflow_dispatch";
  const release = isManual
    ? (env.RELEASE_INPUT ?? "")
    : await latestRelease(deps.fetchImpl ?? globalThis.fetch);
  if (!RELEASE.test(release)) {
    throw new Error("the release is not one MAJOR.MINOR.PATCH");
  }
  if (isManual) {
    return { proceed: true, release, message: `Claude Code ${release}: started by hand` };
  }

  const list = deps.listArtifacts ?? ((path: string) => api(path));
  const count = async (result: string): Promise<number> =>
    validMainArtifacts(
      await list(
        `/repos/${env.GITHUB_REPOSITORY ?? ""}/actions/artifacts?per_page=100&name=on-claude-code-release-${result}-${release}`,
      ),
    ).length;
  if ((await count("passed")) > 0) {
    return { proceed: false, release, message: `Claude Code ${release} already passed its checks` };
  }
  const failures = await count("failed");
  if (failures >= FAILURE_STRIKE_LIMIT) {
    return {
      proceed: false,
      release,
      message: `::notice::Claude Code ${release} failed its checks ${String(failures)} times; start this workflow by hand to check it again`,
    };
  }
  return { proceed: true, release, message: `Claude Code ${release} has no passed check yet` };
}

export async function main(
  env: Readonly<Record<string, string | undefined>> = process.env,
  deps: SelectDeps = {},
): Promise<number> {
  try {
    const { proceed, release, message } = await selectRelease(env, deps);
    process.stdout.write(`${message}\n`);
    appendGithubKeyValues(env.GITHUB_OUTPUT, { proceed: String(proceed), release });
    return 0;
  } catch (error) {
    const text = error instanceof Error ? error.message : String(error);
    process.stdout.write(`::error::${text.replace(/[\r\n]+/g, " ")}\n`);
    return 1;
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exitCode = await main();
}
