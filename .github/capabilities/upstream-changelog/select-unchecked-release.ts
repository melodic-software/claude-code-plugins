import process from "node:process";
import { pathToFileURL } from "node:url";

import { setOutputs } from "../../scripts/lib/step-runtime.mjs";
import {
  api,
  FAILURE_STRIKE_LIMIT,
  RELEASE,
  validMainArtifacts,
} from "../../scripts/upstream-apply-changelog/upstream-apply-changelog.mjs";
import { readLatestClaudeCodeRelease } from "./npm-latest-release.ts";

export interface SelectDeps {
  readonly fetchImpl?: typeof fetch;
  readonly listArtifacts?: (path: string) => Promise<unknown>;
}

export interface Selection {
  readonly scrub: boolean;
  readonly flags: boolean;
  readonly release: string;
  readonly message: string;
}

async function latestRelease(fetchImpl: typeof fetch): Promise<string> {
  const result = await readLatestClaudeCodeRelease(fetchImpl);
  if (!result.ok) {
    if (result.reason === "http") {
      throw new Error(`npm answered ${String(result.status)} for the latest release`);
    }
    throw result.error instanceof Error ? result.error : new Error(String(result.error));
  }
  return result.version;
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
    return {
      scrub: true,
      flags: true,
      release,
      message: `Claude Code ${release}: started by hand`,
    };
  }

  const list = deps.listArtifacts ?? ((path: string) => api(path));
  const count = async (result: string): Promise<number> =>
    validMainArtifacts(
      await list(
        `/repos/${env.GITHUB_REPOSITORY ?? ""}/actions/artifacts?per_page=100&name=on-claude-code-release-${result}-${release}`,
      ),
    ).length;
  const needs = async (check: string): Promise<boolean> =>
    (await count(`${check}-passed`)) === 0 &&
    (await count(`${check}-failed`)) < FAILURE_STRIKE_LIMIT;
  const scrub = await needs("scrub");
  const flags = await needs("flags");
  const open = [scrub && "scrub", flags && "flags"].filter(Boolean).join(", ");
  return {
    scrub,
    flags,
    release,
    message: open
      ? `Claude Code ${release} still needs: ${open}`
      : `::notice::Claude Code ${release}: each check passed once or failed ${String(FAILURE_STRIKE_LIMIT)} times; start this workflow by hand to check it again`,
  };
}

export async function main(
  env: Readonly<Record<string, string | undefined>> = process.env,
  deps: SelectDeps = {},
): Promise<number> {
  try {
    const { scrub, flags, release, message } = await selectRelease(env, deps);
    process.stdout.write(`${message}\n`);
    setOutputs(
      {
        proceed: String(scrub || flags),
        release,
        scrub: String(scrub),
        flags: String(flags),
      },
      env.GITHUB_OUTPUT,
      { singleLine: true },
    );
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
