import process from "node:process";
import { pathToFileURL } from "node:url";

import type { EscalateReason } from "./classify-ejection.ts";
import type { MergeQueuePolicy } from "./config.ts";
import { DEFAULT_MERGE_QUEUE_POLICY, loadMergeQueuePolicyFile } from "./config.ts";
import type { EscalatePrResult, PrEscalationPort } from "./pr-escalation-publisher.ts";
import { createPrEscalationPublisher } from "./pr-escalation-publisher.ts";

export interface EscalationPayload {
  readonly prNumber: number;
  readonly headBranch: string;
  readonly headSha: string;
  readonly reason: EscalateReason;
  readonly protectedFiles: readonly string[];
  readonly failingCheckNames: readonly string[];
  readonly removalReason: string;
  readonly detail: string;
}

export interface EscalatePrCliEnv {
  readonly GITHUB_REPOSITORY?: string | undefined;
  readonly GH_TOKEN?: string | undefined;
  readonly GITHUB_API_URL?: string | undefined;
  readonly PIPELINE_CONFIG_FILE?: string | undefined;
  readonly ESCALATION_JSON?: string | undefined;
  readonly WR_RUN_URL?: string | undefined;
}

export interface EscalatePrCliDeps {
  readonly publisher?: PrEscalationPort | undefined;
  readonly policy?: MergeQueuePolicy | undefined;
  readonly writeStdout?: ((text: string) => void) | undefined;
}

export function parseEscalationPayload(rawJson: string): EscalationPayload {
  const parsed = JSON.parse(rawJson) as Partial<EscalationPayload> | null;
  if (!parsed || typeof parsed !== "object") {
    throw new Error("ESCALATION_JSON must be a JSON object");
  }
  if (typeof parsed.prNumber !== "number" || !Number.isSafeInteger(parsed.prNumber) || parsed.prNumber < 1) {
    throw new Error("ESCALATION_JSON.prNumber must be a positive integer");
  }
  if (parsed.reason !== "protected-files" && parsed.reason !== "files-truncated") {
    throw new Error(`Unsupported escalation reason: ${String(parsed.reason)}`);
  }
  return Object.freeze({
    prNumber: parsed.prNumber,
    headBranch: String(parsed.headBranch ?? ""),
    headSha: String(parsed.headSha ?? ""),
    reason: parsed.reason,
    protectedFiles: Object.freeze(
      Array.isArray(parsed.protectedFiles) ? parsed.protectedFiles.map(String) : [],
    ),
    failingCheckNames: Object.freeze(
      Array.isArray(parsed.failingCheckNames) ? parsed.failingCheckNames.map(String) : [],
    ),
    removalReason: String(parsed.removalReason ?? ""),
    detail: String(parsed.detail ?? ""),
  });
}

export function renderEscalationBody(payload: EscalationPayload, runUrl: string): string {
  const lines = [
    "### Merge-Queue Ejection Escalated",
    "",
    `Automatic merge-queue remediation stopped for \`${payload.headBranch || "this branch"}\` at \`${payload.headSha.slice(0, 12)}\`.`,
    "",
    `- **Escalation reason:** \`${payload.reason}\``,
    `- **Queue removal reason:** \`${payload.removalReason || "unknown"}\``,
  ];
  if (payload.failingCheckNames.length > 0) {
    lines.push(
      `- **Failing check(s):** ${payload.failingCheckNames.map((name) => `\`${name}\``).join(", ")}`,
    );
  }
  if (payload.protectedFiles.length > 0) {
    const shown = payload.protectedFiles.slice(0, 20).map((file) => `\`${file}\``).join(", ");
    lines.push(`- **Protected path(s):** ${shown}`);
  }
  if (runUrl) {
    lines.push(`- **Failed merge-group run:** ${runUrl}`);
  }
  lines.push(
    "",
    payload.detail || "Session review is required before re-queuing this pull request.",
  );
  return lines.join("\n");
}

function resolvePolicy(env: EscalatePrCliEnv, override?: MergeQueuePolicy): MergeQueuePolicy {
  if (override) {
    return override;
  }
  const configFile = env.PIPELINE_CONFIG_FILE?.trim();
  return configFile ? loadMergeQueuePolicyFile(configFile) : DEFAULT_MERGE_QUEUE_POLICY;
}

export async function runEscalatePrCli(
  env: EscalatePrCliEnv = process.env,
  deps: EscalatePrCliDeps = {},
): Promise<EscalatePrResult> {
  const rawJson = (env.ESCALATION_JSON ?? "").trim();
  if (!rawJson) {
    throw new Error("Missing ESCALATION_JSON");
  }
  const payload = parseEscalationPayload(rawJson);
  const policy = resolvePolicy(env, deps.policy);
  const escalationLabel = policy.unblock.escalationLabel;
  const publisher =
    deps.publisher ??
    createPrEscalationPublisher({
      repository: (env.GITHUB_REPOSITORY ?? "").trim(),
      token: env.GH_TOKEN,
      apiUrl: env.GITHUB_API_URL || undefined,
      escalationLabel,
    });
  const runUrl = (env.WR_RUN_URL ?? "").trim();
  const result = await publisher.escalatePr({
    prNumber: payload.prNumber,
    dedupeKey: "merge-queue-unblock-escalation",
    body: renderEscalationBody(payload, runUrl),
    fingerprint: `${payload.headSha}:${payload.reason}:${payload.removalReason}`,
    label: escalationLabel,
  });
  const writeStdout = deps.writeStdout ?? ((text) => process.stdout.write(text));
  writeStdout(`${JSON.stringify(result)}\n`);
  return result;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  runEscalatePrCli()
    .then(() => {
      process.exitCode = 0;
    })
    .catch((error: unknown) => {
      const message = error instanceof Error ? error.message : String(error);
      process.stderr.write(`run-escalate-pr: ${message}\n`);
      process.exitCode = 1;
    });
}
