import { existsSync, readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";

import {
  isEmptyDocument,
  parsesAsMapping,
  readItemNames,
} from "../skills/check/scripts/yaml-mapping.mjs";

const CURRENT_FOLDER = "docs/conventions/ecosystems";
const RECORD_FOLDERS = [CURRENT_FOLDER, ".claude/ecosystems"];
const LAYERS = [".yaml", ".org.yaml", ".local.yaml"];
const LINT_ONLY_RECORD = /^(?:yaml|cross-cutting)(?<layer>(?:\.org|\.local)?\.yaml)$/;
const LINT_ONLY_IDS = ["cross-cutting", "yaml"];
const RECORD_ID = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;

function readAutomationEcosystems(root) {
  const autoPath = join(root, "automation.json");
  if (!existsSync(autoPath)) return {};
  try {
    const parsed = JSON.parse(readFileSync(autoPath, "utf8"));
    const ecosystems = parsed?.conventions?.ecosystems;
    return ecosystems && typeof ecosystems === "object" && !Array.isArray(ecosystems)
      ? ecosystems
      : {};
  } catch {
    return {};
  }
}

const hasRecord = (root, id, autoEcos = readAutomationEcosystems(root)) =>
  Object.hasOwn(autoEcos, id) ||
  RECORD_FOLDERS.some((folder) =>
    LAYERS.some((layer) => existsSync(join(root, folder, `${id}${layer}`))),
  );

function suggestRecord(root, gate, layer, autoEcos) {
  const isFreeId =
    RECORD_ID.test(gate) &&
    !LINT_ONLY_RECORD.test(`${gate}.yaml`) &&
    !hasRecord(root, gate, autoEcos);
  return isFreeId
    ? `${CURRENT_FOLDER}/${gate}${layer}`
    : `${CURRENT_FOLDER}/<name>${layer} (a name that no record has)`;
}

function gateMessage(root, where, gate, layer, autoEcos) {
  return `${where}: gate ${gate} never runs. /toolchain:check skips the yaml and cross-cutting records, and /toolchain:lint runs no gates. Fix: unless another record already runs this command, write ${suggestRecord(root, gate, layer, autoEcos)} with the gate's cmd as check-cmd, globs for the files it checks, and build-cmd and test-cmd set to null. Put its requires under requires.check-cmd and its remediation in notes. Then delete the gate here, and delete this file when no key is left. Not a fix: renaming the gate, changing its trigger-globs, or deleting it while no other record runs the command.`;
}

function automationGateMessage(root, id, gate, autoEcos) {
  const record = `automation.json#conventions.ecosystems.${id}`;
  const isFreeId =
    RECORD_ID.test(gate) && !LINT_ONLY_IDS.includes(gate) && !hasRecord(root, gate, autoEcos);
  const target = `conventions.ecosystems.${isFreeId ? gate : "<name>"}`;
  return `${record}: gate ${gate} never runs. /toolchain:check skips the yaml and cross-cutting records, and /toolchain:lint runs no gates. Fix: unless another record already runs this command, add ${target} in automation.json${isFreeId ? "" : " (a name that no record has)"} with the gate's cmd as check-cmd, globs for the files it checks, and build-cmd and test-cmd set to null. Put its requires under requires.check-cmd and its remediation in notes. Then delete the gate from ${record}, and delete only that ecosystem's entry when no key is left in it. Not a fix: renaming the gate, changing its trigger-globs, or deleting it while no other record runs the command.`;
}

function findGateProblems(root, { file, layer }, autoEcos) {
  const text = readFileSync(join(root, file), "utf8");
  if (isEmptyDocument(text)) return [];
  if (!parsesAsMapping(text)) {
    return [
      `${file}: cannot be read as one block-style YAML mapping, so its gates cannot be checked. Fix: correct any syntax error or repeated key, and write the record in block style (one "key: value" per line) without aliases, merge keys or "? " keys. Not a fix: deleting or renaming a record that still holds a key.`,
    ];
  }
  return readItemNames(text, "gates").map((name, index) =>
    gateMessage(root, file, name ?? `#${index + 1}`, layer, autoEcos),
  );
}

function findAutomationGateProblems(root, autoEcos) {
  const problems = [];
  for (const id of LINT_ONLY_IDS) {
    const record = autoEcos[id];
    if (!record || typeof record !== "object" || !Array.isArray(record.gates)) continue;
    record.gates.forEach((entry, index) => {
      const gate = typeof entry?.name === "string" && entry.name ? entry.name : `#${index + 1}`;
      problems.push(automationGateMessage(root, id, gate, autoEcos));
    });
  }
  return problems;
}

function listLintOnlyRecords(root) {
  return RECORD_FOLDERS.filter((folder) => existsSync(join(root, folder))).flatMap((folder) =>
    readdirSync(join(root, folder))
      .sort()
      .map((name) => ({
        file: `${folder}/${name}`,
        layer: LINT_ONLY_RECORD.exec(name)?.groups.layer,
      }))
      .filter(({ layer }) => layer),
  );
}

function main([root, ...rest]) {
  if (!root || rest.length > 0 || !existsSync(root)) {
    process.stderr.write("usage: check-record-gates.mjs <repo-root>\n");
    return 2;
  }
  const autoEcos = readAutomationEcosystems(root);
  const problems = [
    ...findAutomationGateProblems(root, autoEcos),
    ...listLintOnlyRecords(root).flatMap((record) => findGateProblems(root, record, autoEcos)),
  ];
  for (const problem of problems) process.stdout.write(`${problem}\n`);
  return problems.length > 0 ? 1 : 0;
}

process.exitCode = main(process.argv.slice(2));
