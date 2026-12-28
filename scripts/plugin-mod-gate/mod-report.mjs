import { dirname, posix, relative, sep } from "node:path";

import { isRecord, isStringList } from "./mod-policy.mjs";
import { isManifestOf, PLUGIN_MANIFEST } from "./plugin-files.mjs";

const UNNAMED = "(unnamed module)";
const CALL = /^[A-Za-z_]\w*\.[A-Za-z_]\w*$/;
const EVENT = /^!?(?:\*|[A-Za-z_]\w*\.(?:\*|[A-Za-z_]\w*))$/;
const UNRESOLVED_HOST = "unresolved:";

const listOf = (value) => (Array.isArray(value) ? value : []);
const isNameList = (value, grammar) =>
  isStringList(value) && value.every((name) => grammar.test(name));

function pluginRelative(root, file) {
  return relative(root, file).split(sep).join(posix.sep);
}

const providedPaths = (report) => listOf(report?.provides?.modules).map((entry) => entry?.path);

export function reportedModules(report) {
  if (typeof report?.manifest?.file !== "string") return [];
  const root = dirname(dirname(report.manifest.file));
  return [report.manifest, ...listOf(report.contents)].flatMap((bucket) =>
    listOf(bucket?.modules).map((entry) => ({
      path:
        typeof entry?.module === "string" && typeof bucket.file === "string"
          ? posix.join(pluginRelative(root, dirname(bucket.file)), entry.module)
          : UNNAMED,
      entry,
    })),
  );
}

export function namesModule(report) {
  return reportedModules(report).length > 0 || listOf(report?.provides?.modules).length > 0;
}

export function usesOf(entry) {
  const uses = entry?.uses;
  const patterns = Array.isArray(entry?.hooks) ? entry.hooks.map((hook) => hook?.pattern) : null;
  const isReadable =
    isNameList(uses?.calls, CALL) &&
    isNameList(uses?.events, EVENT) &&
    isNameList(patterns, EVENT) &&
    isStringList(uses?.hosts?.named) &&
    isNameList(uses?.hosts?.unread, CALL);
  if (!isReadable) return null;
  return {
    calls: uses.calls,
    hooks: [...uses.events, ...patterns],
    hosts: [...uses.hosts.named, ...uses.hosts.unread.map((call) => UNRESOLVED_HOST + call)],
  };
}

function contractProblems(report) {
  const buckets = [report.manifest, ...listOf(report.contents)];
  const isBucket = (bucket) =>
    isRecord(bucket) &&
    typeof bucket.file === "string" &&
    Array.isArray(bucket.errors) &&
    Array.isArray(bucket.warnings);
  const checks = {
    success: typeof report.success === "boolean",
    "strict: true": report.strict === true,
    target: typeof report.target === "string",
    "manifest and contents, each with file, errors and warnings":
      Array.isArray(report.contents) && buckets.every(isBucket),
    "provides.modules": isStringList(
      Array.isArray(report.provides?.modules) ? providedPaths(report) : null,
    ),
  };
  return Object.entries(checks)
    .filter(([, isValid]) => !isValid)
    .map(
      ([field]) =>
        `the validate report has no valid ${field}; if Claude Code changed the report, update scripts/plugin-mod-gate/mod-report.mjs`,
    );
}

function identityProblems(plugin, pluginDir, report) {
  return [report.target, report.manifest.file].every((file) => isManifestOf(pluginDir, file))
    ? []
    : [
        `the validate report is about another path than ${plugin}'s ${PLUGIN_MANIFEST}; run \`claude plugin validate --json --strict\` on the directory being checked`,
      ];
}

function outcomeProblems(report) {
  const buckets = [report.manifest, ...listOf(report.contents)];
  const total = (kind) => buckets.reduce((sum, bucket) => sum + listOf(bucket?.[kind]).length, 0);
  const isLeftToExemptions = total("errors") === 0 && total("warnings") > 0;
  return report.success === true || isLeftToExemptions
    ? []
    : ["`claude plugin validate` did not succeed; fix the errors it reports"];
}

function coverageProblems(report, declaredPaths) {
  const reported = new Set(reportedModules(report).map(({ path }) => path));
  const provided = new Set(providedPaths(report));
  const expected = new Set([...declaredPaths, ...provided]);
  return [
    ...[...expected]
      .filter((path) => !reported.has(path))
      .map(
        (path) =>
          `the validate report lists no capabilities for ${path}; fix the errors it reports, and declare the module in hooks/hooks.json, where validate reads it`,
      ),
    ...[...reported]
      .filter((path) => !provided.has(path))
      .map(
        (path) =>
          `the validate report lists ${path} but leaves it out of provides.modules; rerun validate, and if Claude Code changed the report, update scripts/plugin-mod-gate/mod-report.mjs`,
      ),
  ];
}

export function reportProblems({ plugin, pluginDir, report, declaredPaths }) {
  if (!isRecord(report))
    return [
      `\`claude plugin validate --json\` returned no JSON report, so its mod is unchecked; run \`claude plugin validate --json --strict plugins/${plugin}\`, then fix what it prints or update Claude Code`,
    ];
  const contract = contractProblems(report);
  if (contract.length) return contract;
  const identity = identityProblems(plugin, pluginDir, report);
  if (identity.length) return identity;
  return [
    ...outcomeProblems(report),
    ...coverageProblems(report, declaredPaths),
    ...reportedModules(report)
      .filter(({ entry }) => !usesOf(entry))
      .map(
        ({ path }) =>
          `the validate report for ${path} lacks a readable uses.calls, uses.events, uses.hosts or hooks[].pattern; if Claude Code changed the report, update scripts/plugin-mod-gate/mod-report.mjs`,
      ),
  ];
}
