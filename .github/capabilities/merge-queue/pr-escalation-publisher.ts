import { paginate } from "../../scripts/lib/github-client.mjs";
import type { GitHubAdapterConfig, GitHubClient } from "./github-queue-reader.ts";
import { resolveGitHubClient, splitRepository } from "./github-queue-reader.ts";

export const DEFAULT_ESCALATION_LABEL = "needs-human";
const DEFAULT_BOT_LOGINS: readonly string[] = Object.freeze(["github-actions[bot]"]);

export interface PrEscalationPublisherConfig extends GitHubAdapterConfig {
  readonly escalationLabel?: string | undefined;
  readonly botLogins?: readonly string[] | undefined;
}

export interface EscalatePrRequest {
  readonly prNumber: number;
  readonly dedupeKey: string;
  readonly body: string;
  readonly fingerprint?: string | undefined;
  readonly existingLabels?: readonly string[] | undefined;
  readonly label?: string | undefined;
}

export interface EscalatePrResult {
  readonly prNumber: number;
  readonly commentAction: "created" | "updated" | "unchanged";
  readonly commentId: number | null;
  readonly label: string;
  readonly labelAdded: boolean;
}

export interface PrEscalationPort {
  escalatePr(request: EscalatePrRequest): Promise<EscalatePrResult>;
}

interface RawComment {
  readonly id?: number;
  readonly body?: string | null;
  readonly user?: { readonly login?: string } | null;
}

interface RawLabel {
  readonly name?: string;
}

function sanitizeMarkerValue(raw: string): string {
  const sanitized = raw
    .trim()
    .replace(/[^A-Za-z0-9._:/-]+/gu, "-")
    .replace(/-{2,}/gu, "-")
    .replace(/^-+|-+$/gu, "");
  if (!sanitized || !/[A-Za-z0-9]/u.test(sanitized)) {
    throw new Error("Escalation marker value must contain at least one identifier character");
  }
  return sanitized;
}

function firstTrimmedLine(text: string | null | undefined): string {
  return String(text ?? "").trimStart().split(/\r?\n/u)[0]?.trim() ?? "";
}

export function escalationStickyMarker(dedupeKey: string): string {
  return `<!-- merge-queue-escalation key=${sanitizeMarkerValue(dedupeKey)} -->`;
}

export function escalationFingerprintMarker(fingerprint: string): string {
  return `<!-- merge-queue-escalation-fingerprint ${sanitizeMarkerValue(fingerprint)} -->`;
}

function renderStickyCommentBody(
  marker: string,
  body: string,
  fingerprint?: string | undefined,
): string {
  const fpLine = fingerprint ? `\n${escalationFingerprintMarker(fingerprint)}` : "";
  return `${marker}${fpLine}\n\n${body.trim()}\n`;
}

async function ensureEscalationLabel(
  github: GitHubClient,
  ownerRepo: string,
  prNumber: number,
  label: string,
  existingLabels?: readonly string[] | undefined,
): Promise<boolean> {
  if (!label) {
    return false;
  }
  const normalizedTarget = label.toLowerCase();
  let currentLabels = existingLabels;
  if (currentLabels === undefined) {
    const fetched = (await paginate(
      github,
      `/repos/${ownerRepo}/issues/${prNumber}/labels`,
      5,
    )) as readonly RawLabel[];
    currentLabels = fetched.map((entry) => String(entry.name ?? "")).filter(Boolean);
  }
  if (currentLabels.some((existing) => existing.trim().toLowerCase() === normalizedTarget)) {
    return false;
  }
  await github("POST", `/repos/${ownerRepo}/issues/${prNumber}/labels`, {
    labels: [label],
  });
  return true;
}

export function createPrEscalationPublisher(
  config: PrEscalationPublisherConfig,
): PrEscalationPort {
  const [owner, repo] = splitRepository(config.repository);
  const ownerRepo = `${owner}/${repo}`;
  const github = resolveGitHubClient(config);
  const defaultLabel = (config.escalationLabel ?? DEFAULT_ESCALATION_LABEL).trim();
  const botLoginSet = new Set(
    (config.botLogins ?? DEFAULT_BOT_LOGINS)
      .map((login) => login.trim().toLowerCase())
      .filter((login) => login.length > 0),
  );

  return Object.freeze({
    async escalatePr(request: EscalatePrRequest): Promise<EscalatePrResult> {
      if (!Number.isSafeInteger(request.prNumber) || request.prNumber < 1) {
        throw new RangeError(`Invalid pull request number: ${String(request.prNumber)}`);
      }
      const marker = escalationStickyMarker(request.dedupeKey);
      const renderedBody = renderStickyCommentBody(marker, request.body, request.fingerprint);
      const fpMarker = request.fingerprint ? escalationFingerprintMarker(request.fingerprint) : "";

      const comments = (await paginate(
        github,
        `/repos/${ownerRepo}/issues/${request.prNumber}/comments`,
        10,
      )) as readonly RawComment[];

      const matchingComments = comments.filter(
        (comment) =>
          botLoginSet.has(String(comment.user?.login ?? "").trim().toLowerCase()) &&
          firstTrimmedLine(comment.body) === marker,
      );
      const existing = matchingComments.at(-1);

      let commentAction: "created" | "updated" | "unchanged";
      let commentId: number | null;

      if (existing && typeof existing.id === "number") {
        const currentBody = String(existing.body ?? "");
        const unchanged = fpMarker
          ? currentBody.includes(fpMarker)
          : currentBody.trim() === renderedBody.trim();
        if (unchanged) {
          commentAction = "unchanged";
          commentId = existing.id;
        } else {
          await github("PATCH", `/repos/${ownerRepo}/issues/comments/${existing.id}`, {
            body: renderedBody,
          });
          commentAction = "updated";
          commentId = existing.id;
        }
      } else {
        const created = (await github(
          "POST",
          `/repos/${ownerRepo}/issues/${request.prNumber}/comments`,
          { body: renderedBody },
        )) as RawComment | null;
        commentAction = "created";
        commentId = typeof created?.id === "number" ? created.id : null;
      }

      const label = (request.label ?? defaultLabel).trim();
      const labelAdded = await ensureEscalationLabel(
        github,
        ownerRepo,
        request.prNumber,
        label,
        request.existingLabels,
      );

      return Object.freeze({
        prNumber: request.prNumber,
        commentAction,
        commentId,
        label,
        labelAdded,
      });
    },
  });
}
