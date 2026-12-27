import { readFileSync } from "node:fs";

export const STANDARDS_LIST_PATH = "components/trusted-actors/trusted-actors.json";

const ACTOR_KEYS = "id,kind,login";
const KINDS = new Set(["human", "bot"]);

const isPlainObject = (value) =>
  typeof value === "object" && value !== null && !Array.isArray(value);

const sortedKeys = (object) =>
  Object.keys(object)
    .sort((a, b) => (a < b ? -1 : a > b ? 1 : 0))
    .join();

export function trustedListPath(env, given) {
  if (env.STANDARDS_DIR) {
    return `${env.STANDARDS_DIR}/${STANDARDS_LIST_PATH}`;
  }
  if (given) {
    return given;
  }
  throw new Error(
    "no standards checkout (STANDARDS_DIR is unset), so the trusted-actor list cannot be read",
  );
}

export const readRawTrustedActors = (listPath) => JSON.parse(readFileSync(listPath, "utf8"));

export function parseTrustedList(list) {
  if (
    !isPlainObject(list) ||
    sortedKeys(list) !== "actors,version" ||
    list.version !== 1 ||
    !Array.isArray(list.actors)
  ) {
    throw new Error("trusted-actor list does not match its schema");
  }
  const ids = new Set();
  const humans = new Set();
  const logins = new Map();
  for (const actor of list.actors) {
    if (
      !isPlainObject(actor) ||
      sortedKeys(actor) !== ACTOR_KEYS ||
      !Number.isSafeInteger(actor.id) ||
      actor.id < 1 ||
      typeof actor.login !== "string" ||
      !KINDS.has(actor.kind)
    ) {
      throw new Error("trusted-actor entry does not match its schema");
    }
    ids.add(actor.id);
    if (actor.kind === "human") {
      humans.add(actor.id);
    }
    logins.set(actor.login.toLowerCase(), actor.id);
  }
  return { ids, humans, logins };
}

export function loadTrustedList(listPath) {
  return parseTrustedList(readRawTrustedActors(listPath));
}
