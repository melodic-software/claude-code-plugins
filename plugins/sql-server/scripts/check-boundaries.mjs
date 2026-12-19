// Run with --experimental-vm-modules: vm.SourceTextModule, which lists each module's static imports, needs it
// (https://nodejs.org/api/vm.html#class-vmsourcetextmodule).
import { existsSync, readFileSync, readdirSync } from 'node:fs';
import { basename, join, posix, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import vm from 'node:vm';

const root = resolve(process.argv[2] ?? fileURLToPath(new URL('../src/', import.meta.url)));
const pluginRoot = resolve(root, '..');
const srcPrefix = `${basename(root)}/`;
const SETUP_IMPORTS = new Set(['mcp/launch-args.mjs', 'launch.mjs']);

if (typeof vm.SourceTextModule !== 'function') {
  process.stderr.write('check-boundaries: vm.SourceTextModule is missing; run node with --experimental-vm-modules\n');
  process.exit(2);
}

const PURE = [/^kernel\/(policy|config|ports)\//, /^features\/[^/]+\/(statement|signature)\.mjs$/];
const isPure = (file) => PURE.some((pattern) => pattern.test(file));

function layerOf(file) {
  if (/^skills\/[^/]+\/scripts\/[^/]+\.mjs$/.test(file)) return 'setup';
  if (file === 'main.mjs' || file === 'launch.mjs') return file.slice(0, -4);
  const [top, slice] = file.split('/');
  if (top === 'features') return `feature:${slice}`;
  if (['kernel', 'mcp', 'adapters'].includes(top)) return top;
  return 'unplaced';
}

function edgeViolation(from, to) {
  const source = layerOf(from);
  const target = layerOf(to);
  if (source === 'main') return undefined;
  if (source === 'setup') {
    if (['setup', 'kernel', 'adapters'].includes(target) || SETUP_IMPORTS.has(to)) return undefined;
    return 'a setup script imports only the kernel, the adapters, mcp/launch-args.mjs and launch.mjs';
  }
  if (target === 'setup') return 'only a setup script imports a setup script';
  if (source === 'launch') return target === 'main' ? undefined : 'launch.mjs imports only main.mjs';
  if (target === 'adapters') return 'only main.mjs imports an adapter';
  if (source === 'kernel' && target !== 'kernel') return 'the kernel imports a slice or an outer layer';
  if (source.startsWith('feature:') && target.startsWith('feature:') && target !== source) return 'a slice imports another slice';
  if (source.startsWith('feature:') && target !== source && target !== 'kernel') return 'a slice imports a layer other than the kernel';
  if (source === 'mcp' && !['mcp', 'kernel'].includes(target)) return 'mcp imports a layer other than the kernel';
  return undefined;
}

const skillsRoot = join(pluginRoot, 'skills');
const setupScripts = existsSync(skillsRoot)
  ? readdirSync(skillsRoot, { withFileTypes: true })
      .filter((entry) => entry.isDirectory() && existsSync(join(skillsRoot, entry.name, 'scripts')))
      .flatMap((entry) =>
        readdirSync(join(skillsRoot, entry.name, 'scripts'))
          .filter((name) => name.endsWith('.mjs'))
          .map((name) => `skills/${entry.name}/scripts/${name}`),
      )
  : [];

const files = [
  ...readdirSync(root, { recursive: true })
    .map((path) => String(path).replaceAll('\\', '/'))
    .filter((path) => path.endsWith('.mjs')),
  ...setupScripts,
].sort();

const pluginPath = (file) => (layerOf(file) === 'setup' ? file : `${srcPrefix}${file}`);
const keyOf = (path) => (path.startsWith(srcPrefix) ? path.slice(srcPrefix.length) : path);

const modules = new Map();
const violations = [];
for (const file of files) {
  const text = readFileSync(join(pluginRoot, pluginPath(file)), 'utf8');
  const { moduleRequests } = new vm.SourceTextModule(text, { identifier: file });
  if (!Array.isArray(moduleRequests)) {
    process.stderr.write('check-boundaries: SourceTextModule has no moduleRequests on this Node.js\n');
    process.exit(2);
  }
  const imports = moduleRequests.map(({ specifier }) => {
    if (specifier.startsWith('#src/')) return { specifier, file: specifier.slice('#src/'.length) };
    if (specifier.startsWith('.')) return { specifier, file: keyOf(posix.join(posix.dirname(pluginPath(file)), specifier)) };
    return { specifier, kind: specifier.startsWith('node:') ? 'builtin' : 'package' };
  });
  modules.set(file, { text, imports });
  if (layerOf(file) === 'unplaced') violations.push(`${file}: sits outside main.mjs, launch.mjs, mcp/, kernel/, features/ and adapters/`);
  for (const { specifier, file: target, kind } of imports) {
    const reason = target ? edgeViolation(file, target) : kind === 'package' && layerOf(file) !== 'adapters' && 'a package import outside an adapter';
    if (reason) violations.push(`${file} imports ${specifier}: ${reason}`);
  }
  if (/\brequire\s*\(/.test(text)) violations.push(`${file}: calls require`);
  if (/\bimport\s*\(\s*[^'"\s]/.test(text)) violations.push(`${file}: imports a module named by a value`);
  for (const [, , specifier] of text.matchAll(/\bimport\s*\(\s*(['"])([^'"]+)\1/g)) {
    if (!specifier.startsWith('.') && !specifier.startsWith('#src/') && layerOf(file) !== 'adapters') violations.push(`${file}: imports ${specifier} at run time outside an adapter`);
  }
}

for (const file of files.filter(isPure)) {
  const seen = new Set();
  const pending = [file];
  while (pending.length > 0) {
    const current = pending.pop();
    if (seen.has(current)) continue;
    seen.add(current);
    const module = modules.get(current);
    if (module === undefined) continue;
    if (/\bprocess\b/.test(module.text)) violations.push(`${file} is pure but reaches ${current}, which names process`);
    for (const { specifier, file: target } of module.imports) {
      if (!target) violations.push(`${file} is pure but reaches ${current}, which imports ${specifier}`);
      else if (layerOf(target) === 'adapters') violations.push(`${file} is pure but reaches ${current}, which imports the adapter ${target}`);
      else pending.push(target);
    }
  }
}

const edges = [...modules].flatMap(([from, { imports }]) => imports.filter(({ file }) => file).map(({ file: to }) => ({ from, to })));
process.stdout.write(`${JSON.stringify({ modules: modules.size, edges, violations }, null, 2)}\n`);
process.exitCode = violations.length > 0 ? 1 : 0;
