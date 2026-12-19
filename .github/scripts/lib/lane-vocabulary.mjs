import { appendFileSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";
import { DO_NOT_MERGE, LANES_APP_LOGIN, MERGE_HOLD_LABELS, OUTSIDE_ACTOR_LABEL, PR_VERIFY_FAILED_LABEL } from "../pr-merge/merge-holds.mjs";

export { DO_NOT_MERGE, LANES_APP_LOGIN, OUTSIDE_ACTOR_LABEL, PR_VERIFY_FAILED_LABEL };

export const ACTIONS_BOT_ID = 41898282; // magic-id: allow GitHub platform github-actions[bot] user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)

export const AGENT_READY = "agent-ready";
export const NEEDS_PROTOTYPE = "needs-prototype";
export const ATTENDED = "attended";
export const HOST_RUN = "host-run";
export const NEEDS_HUMAN = "needs-human";

export const REFINE_MARKER = "<!-- intake-triage refinement -->";

export const DISPATCH_HOLDS = Object.freeze([DO_NOT_MERGE, NEEDS_HUMAN]);
export const FEEDBACK_HOLDS = Object.freeze([DO_NOT_MERGE]);
export const SHARED_COPY_HOLDS = Object.freeze([DO_NOT_MERGE]);
export const ARM_HOLDS = MERGE_HOLD_LABELS;
export const WIP_CAP_HOLDS = new Set([NEEDS_HUMAN, DO_NOT_MERGE]);

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url) && process.argv.includes("--emit-actions-bot-id")) {
  const line = `bot-sender-ids=${ACTIONS_BOT_ID}\n`;
  if (process.env.GITHUB_OUTPUT) appendFileSync(process.env.GITHUB_OUTPUT, line);
  else process.stdout.write(line);
}
