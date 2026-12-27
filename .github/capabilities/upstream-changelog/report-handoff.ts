import process from "node:process";
import { pathToFileURL } from "node:url";

import { appendSummary } from "../../scripts/lib/step-runtime.mjs";

export interface HandoffNotice {
  readonly level: "warning" | "notice";
  readonly line: string;
}

export function formatHandoffNotice(
  env: Readonly<Record<string, string | undefined>>,
): HandoffNotice | null {
  const leg = env.LEG ?? "key";
  const release = env.RELEASE ?? "";
  if (leg === "key") {
    const laneClass = env.LANE_CLASS ?? "";
    const line =
      laneClass === "auth"
        ? `the API refused ISSUE_LANE_CLAUDE_API_KEY (class auth); the owner must replace the secret, and apply-changelog-subscription runs release ${release} on the subscription token`
        : `ISSUE_LANE_CLAUDE_API_KEY hit a credit stop (class credit-stop); apply-changelog-subscription runs release ${release} on the subscription token`;
    return { level: "warning", line };
  }
  if (leg === "subscription") {
    const reason = env.HANDOFF_REASON || "unknown";
    const line = `ISSUE_LANE_CLAUDE_CODE_OAUTH_TOKEN handed off (${reason}); apply-changelog-fallback runs release ${release} on FALLBACK_CLAUDE_CODE_OAUTH_TOKEN`;
    return { level: "notice", line };
  }
  return null;
}

export function main(env: Readonly<Record<string, string | undefined>> = process.env): number {
  const notice = formatHandoffNotice(env);
  if (!notice) return 0;
  process.stdout.write(`::${notice.level}::${notice.line}\n`);
  appendSummary(notice.line, env.GITHUB_STEP_SUMMARY);
  return 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exitCode = main();
}
