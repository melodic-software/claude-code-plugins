import fs from "node:fs";
import process from "node:process";

export interface TrustedDispatcherEnv {
  readonly GITHUB_RUN_ATTEMPT?: string | undefined;
  readonly APP_SENDER_ID?: string | undefined;
  readonly ACTOR_ID?: string | undefined;
  readonly LIST?: string | undefined;
}

export interface DispatcherGuardResult {
  readonly ok: boolean;
  readonly message?: string;
}

interface TrustedActorsDoc {
  readonly version?: unknown;
  readonly actors?: unknown;
}

const POSITIVE_INT_RE = /^[1-9][0-9]*$/u;

export function evaluateTrustedDispatcher(
  env: TrustedDispatcherEnv,
  readText: (filePath: string) => string = (filePath) =>
    fs.readFileSync(filePath, "utf8"),
): DispatcherGuardResult {
  if ((env.GITHUB_RUN_ATTEMPT ?? "") !== "1") {
    return {
      ok: false,
      message:
        "::error::rerun-refused: a re-run of this workflow is not supported; dispatch it again",
    };
  }
  const appSenderId = env.APP_SENDER_ID ?? "";
  if (!POSITIVE_INT_RE.test(appSenderId)) {
    return {
      ok: false,
      message:
        "::error::the AUTOMATION_LANES_APP_SENDER_ID variable must hold the lanes App bot's numeric user id",
    };
  }
  const actorId = env.ACTOR_ID ?? "";
  if (actorId === appSenderId) {
    return {
      ok: false,
      message: "::error::bot-actor: the lanes App bot cannot dispatch this lane",
    };
  }
  if (!POSITIVE_INT_RE.test(actorId) || !env.LIST) {
    return {
      ok: false,
      message: "::error::untrusted-actor: the dispatcher is not a listed human",
    };
  }
  let parsed: TrustedActorsDoc;
  try {
    parsed = JSON.parse(readText(env.LIST)) as TrustedActorsDoc;
  } catch {
    return {
      ok: false,
      message: "::error::untrusted-actor: the dispatcher is not a listed human",
    };
  }
  const numericActor = Number(actorId);
  const isListedHuman =
    parsed.version === 1 &&
    Array.isArray(parsed.actors) &&
    parsed.actors.some(
      (entry: unknown) =>
        Boolean(entry) &&
        typeof entry === "object" &&
        (entry as { id?: unknown; kind?: unknown }).id === numericActor &&
        (entry as { id?: unknown; kind?: unknown }).kind === "human",
    );
  if (!isListedHuman) {
    return {
      ok: false,
      message: "::error::untrusted-actor: the dispatcher is not a listed human",
    };
  }
  return { ok: true };
}

if (process.argv[1]?.endsWith("check-trusted-dispatcher.ts")) {
  const result = evaluateTrustedDispatcher(process.env);
  if (!result.ok) {
    process.stdout.write(`${result.message}\n`);
    process.exitCode = 1;
  }
}
