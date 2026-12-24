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
const RECORD_ID = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;

const hasRecord = (root, id) =>
  RECORD_FOLDERS.some((folder) =>
    LAYERS.some((layer) => existsSync(join(root, folder, `${id}${layer}`))),
  );

function suggestRecord(root, gate, layer) {
  const isFreeId =
    RECORD_ID.test(gate) && !LINT_ONLY_RECORD.test(`${gate}.yaml`) && !hasRecord(root, gate);
  return isFreeId
    ? `${CURRENT_FOLDER}/${gate}${layer}`
    : `${CURRENT_FOLDER}/<name>${layer} (a name that no record has)`;
}

function findGateProblems(root, { file, layer }) {
  const text = readFileSync(join(root, file), "utf8");
  if (isEmptyDocument(text)) return [];
  if (!parsesAsMapping(text)) {
    return [
      `${file}: cannot be read as one block-style YAML mapping, so its gates cannot be checked. Fix: correct any syntax error or repeated key, and write the record in block style (one "key: value" per line) without aliases, merge keys or "? " keys. Not a fix: deleting or renaming a record that still holds a key.`,
    ];
  }
  return readItemNames(text, "gates").map((name, index) => {
    const gate = name ?? `#${index + 1}`;
    return `${file}: gate ${gate} never runs. /toolchain:check skips the yaml and cross-cutting records, and /toolchain:lint runs no gates. Fix: unless another record already runs this command, write ${suggestRecord(root, gate, layer)} with the gate's cmd as check-cmd, globs for the files it checks, and build-cmd and test-cmd set to null. Put its requires under requires.check-cmd and its remediation in notes. Then delete the gate here, and delete this file when no key is left. Not a fix: renaming the gate, changing its trigger-globs, or deleting it while no other record runs the command.`;
  });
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
  const problems = listLintOnlyRecords(root).flatMap((record) => findGateProblems(root, record));
  for (const problem of problems) process.stdout.write(`${problem}\n`);
  return problems.length > 0 ? 1 : 0;
}

process.exitCode = main(process.argv.slice(2));
