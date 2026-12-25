/**
 * What the policy does with a command it cannot read. The Bash guards do the same in
 * `hooks/unread-command.sh`, from the same `guarded-text.txt`; this policy owns only the git rules.
 */
import { readFileSync } from "node:fs";

const OWNERS = new Set(["BLOCK_DANGEROUS_GIT", "BLOCK_NO_VERIFY"]);
const RULES = readFileSync(new URL("./guarded-text.txt", import.meta.url), "utf8")
  .split(/\r?\n/)
  .filter((line) => OWNERS.has(line.split(" ", 1)[0]))
  .map((line) => new RegExp(line.slice(line.indexOf(" ") + 1)));

function simpleCommands(text) {
  return text
    .replace(/[\\`]\n|[\r\t]/g, " ")
    .replaceAll("\\n", ";")
    .replaceAll("`", " $ ")
    .replaceAll("\\", "/")
    .replace(/>&|&>/g, " > ")
    .replace(/[\n|&()]/g, ";")
    .replace(/[[\]{},]/g, " ")
    .replace(/[<>]/g, " $& ")
    .toLowerCase()
    .split(";")
    .map((part) => ` ${part.trim().replace(/ +/g, " ")} `);
}

export function textNamesGuardedGit(text) {
  const spellings = new Set([
    text.replace(/['"]/g, " "),
    text.replace(/['"`]/g, ""),
    text.replace(/'[^']*'|"[^"]*"/g, " "),
  ]);
  return [...spellings]
    .flatMap(simpleCommands)
    .some((command) => RULES.some((rule) => rule.test(command)));
}

export function unreadNotice(why) {
  return `guardrails: a guard could not read this command (${why}). Its text names no guarded action, so the call is allowed.`;
}
