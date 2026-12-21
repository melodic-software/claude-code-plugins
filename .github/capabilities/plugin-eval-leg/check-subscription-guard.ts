import process from "node:process";
import { pathToFileURL } from "node:url";

import { hasEffectiveCaseFilter } from "./shared.ts";

export interface SubscriptionGuardEnv {
  readonly REF?: string | undefined;
  readonly DEFAULT_BRANCH?: string | undefined;
  readonly CASE?: string | undefined;
  readonly CASES?: string | undefined;
  readonly TAGS?: string | undefined;
}

export interface GuardResult {
  readonly ok: boolean;
  readonly message?: string;
}

export function evaluateSubscriptionGuard(env: SubscriptionGuardEnv): GuardResult {
  const expectedRef = `refs/heads/${env.DEFAULT_BRANCH ?? ""}`;
  if ((env.REF ?? "") !== expectedRef) {
    return {
      ok: false,
      message:
        "::error::the subscription token runs a suite only when dispatched on the default branch; no case runs",
    };
  }
  if (
    !hasEffectiveCaseFilter({
      caseGlob: env.CASE,
      cases: env.CASES,
      tags: env.TAGS,
    })
  ) {
    return {
      ok: false,
      message:
        "::error::a suite run on the subscription token must name case, cases or tag, never the whole suite; no case runs",
    };
  }
  return { ok: true };
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const result = evaluateSubscriptionGuard(process.env);
  if (!result.ok) {
    process.stdout.write(`${result.message}\n`);
    process.exitCode = 1;
  }
}
