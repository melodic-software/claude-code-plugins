import { existsSync, readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";

import { parsesAsMapping, readItemNames } from "../skills/check/scripts/yaml-mapping.mjs";

const RECORD_FOLDERS = ["docs/conventions/ecosystems", ".claude/ecosystems"];
const LINT_ONLY_RECORD = /^(?:yaml|cross-cutting)(?<layer>(?:\.org|\.local)?\.yaml)$/;
const RECORD_ID = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;

function findGateProblems({ folder, file, layer }, text) {
  if (!parsesAsMapping(text)) {
    return [
      `${file}: is not a YAML mapping, so its gates cannot be read. Fix: correct the YAML. Not a fix: deleting the file.`,
    ];
  }
  return readItemNames(text, "gates").map((name, index) => {
    const gate = name ?? `#${index + 1}`;
    const ownRecord = `${folder}/${RECORD_ID.test(gate) ? gate : "<name>"}${layer}`;
    return `${file}: gate ${gate} never runs. /toolchain:check skips the yaml and cross-cutting records, and /toolchain:lint runs no gates. Fix: write ${ownRecord} with the gate's cmd as check-cmd, globs for the files it checks, and build-cmd and test-cmd set to null. Put its requires under requires.check-cmd and its remediation in notes. Then delete the gate here. Not a fix: renaming the gate, changing its trigger-globs, or deleting it without that record.`;
  });
}

function listLintOnlyRecords(root) {
  return RECORD_FOLDERS.filter((folder) => existsSync(join(root, folder))).flatMap((folder) =>
    readdirSync(join(root, folder))
      .sort()
      .map((name) => ({ folder, file: `${folder}/${name}`, layer: LINT_ONLY_RECORD.exec(name)?.groups.layer }))
      .filter(({ layer }) => layer),
  );
}

function main([root, ...rest]) {
  if (!root || rest.length > 0 || !existsSync(root)) {
    process.stderr.write("usage: check-record-gates.mjs <repo-root>\n");
    return 2;
  }
  const problems = listLintOnlyRecords(root).flatMap((record) =>
    findGateProblems(record, readFileSync(join(root, record.file), "utf8")),
  );
  for (const problem of problems) process.stdout.write(`${problem}\n`);
  return problems.length > 0 ? 1 : 0;
}

process.exitCode = main(process.argv.slice(2));
