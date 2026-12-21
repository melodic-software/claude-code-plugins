import process from "node:process";
import { pathToFileURL } from "node:url";

import { hasEffectiveCaseFilter } from "./shared.ts";

export interface KeyStopEnv {
  readonly MODE?: string | undefined;
  readonly REASON?: string | undefined;
  readonly EVENT?: string | undefined;
  readonly NEXT?: string | undefined;
  readonly CASE?: string | undefined;
  readonly CASES?: string | undefined;
  readonly TAGS?: string | undefined;
}

export interface SubscriptionStopEnv {
  readonly MODE?: string | undefined;
  readonly REASON?: string | undefined;
  readonly KEY_REASON?: string | undefined;
}

export interface CredentialStopOutcome {
  readonly exitCode: number;
  readonly message: string;
}

export function evaluateKeyStop(env: KeyStopEnv): CredentialStopOutcome {
  const mode = env.MODE ?? "";
  const reason = env.REASON ?? "";
  const event = env.EVENT ?? "";
  const next = env.NEXT ?? "";

  if (mode === "pass") {
    if (next === "subscription") {
      return {
        exitCode: 0,
        message: `::notice::EVALS_CLAUDE_API_KEY stopped (${reason}), so the subscription leg runs the pass`,
      };
    }
    return {
      exitCode: 1,
      message: `::error::EVALS credentials not assigned or used up: EVALS_CLAUDE_API_KEY stopped (${reason}) and this pass may not move to the subscription token, so it ran no case; reassign the EVALS role through the account rotation tool (docs/review/evals.md)`,
    };
  }

  if (event !== "workflow_dispatch") {
    return {
      exitCode: 0,
      message: `::warning::EVALS_CLAUDE_API_KEY stopped (${reason}), so no case ran; a pull request run never moves to the subscription token (docs/review/evals.md)`,
    };
  }

  const filtered = hasEffectiveCaseFilter({
    caseGlob: env.CASE,
    cases: env.CASES,
    tags: env.TAGS,
  });
  if (next === "subscription" && !filtered) {
    return {
      exitCode: 1,
      message: `::error::EVALS credentials not assigned or used up: EVALS_CLAUDE_API_KEY stopped (${reason}), and the EVALS subscription token runs only a suite that names case, cases or tag, so no case ran; name the cases, or reassign the EVALS key through the account rotation tool (docs/review/evals.md)`,
    };
  }
  if (next === "subscription") {
    return {
      exitCode: 0,
      message: `::notice::EVALS_CLAUDE_API_KEY stopped (${reason}), so the subscription leg runs the suite`,
    };
  }
  return {
    exitCode: 1,
    message: `::error::EVALS credentials not assigned or used up: EVALS_CLAUDE_API_KEY stopped (${reason}), so no case ran; reassign the EVALS role through the account rotation tool (docs/review/evals.md)`,
  };
}

export function evaluateSubscriptionStop(
  env: SubscriptionStopEnv,
): CredentialStopOutcome {
  const mode = env.MODE ?? "";
  const reason = env.REASON ?? "";
  const keyReason = env.KEY_REASON ?? "";
  if (mode === "pass") {
    return {
      exitCode: 1,
      message: `::error::EVALS credentials not assigned or used up: EVALS_CLAUDE_API_KEY stopped (${keyReason}) and EVALS_CLAUDE_CODE_OAUTH_TOKEN stopped (${reason}), so the pass uploads no result; no fallback leg runs, so reassign the EVALS role through the account rotation tool (docs/review/evals.md)`,
    };
  }
  return {
    exitCode: 1,
    message: `::error::EVALS credentials not assigned or used up: EVALS_CLAUDE_API_KEY stopped (${keyReason}) and EVALS_CLAUDE_CODE_OAUTH_TOKEN stopped (${reason}), so no case ran; no fallback leg runs, so reassign the EVALS role through the account rotation tool (docs/review/evals.md)`,
  };
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const subcommand = process.argv[2];
  if (subcommand === "key") {
    const result = evaluateKeyStop(process.env);
    process.stdout.write(`${result.message}\n`);
    process.exitCode = result.exitCode;
  } else if (subcommand === "subscription") {
    const result = evaluateSubscriptionStop(process.env);
    process.stdout.write(`${result.message}\n`);
    process.exitCode = result.exitCode;
  } else {
    process.stderr.write("usage: report-credential-stop.ts <key|subscription>\n");
    process.exitCode = 2;
  }
}
