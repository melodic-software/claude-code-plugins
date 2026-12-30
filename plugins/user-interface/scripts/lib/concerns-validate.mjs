import { existsSync, readdirSync, statSync } from "node:fs";
import { isAbsolute, join, relative, resolve, sep } from "node:path";

import { validate } from "./routing-validate.mjs";

const fileError = (root, path) => {
  const full = resolve(root, path);
  const rel = relative(root, full);
  if (rel.startsWith(`..${sep}`) || rel === ".." || isAbsolute(rel))
    return `${path} leaves the plugin root`;
  return existsSync(full) && statSync(full).isFile() ? null : `no file ${path}`;
};

export function checkConcerns(table, { pluginRoot, schema, routing }) {
  const errors = validate(schema, table);
  if (errors.length) return errors;
  const types = new Set(
    readdirSync(join(pluginRoot, "reference/types"))
      .filter((f) => f.endsWith(".md"))
      .map((f) => f.slice(0, -3)),
  );
  const routed = new Set(routing.rows.map((r) => r.concern));
  const seen = new Set();
  const orders = new Map();
  const file = (at, path) => {
    const error = fileError(pluginRoot, path);
    if (error) errors.push(`${at}: ${error}`);
  };
  const listed = (at, known, values, missing) => {
    for (const [j, v] of values.entries())
      if (!known.has(v)) errors.push(`${at}[${j}]: ${missing(v)}`);
  };
  table.concerns.forEach((c, i) => {
    const at = `$.concerns[${i}]`;
    if (seen.has(c.id)) errors.push(`${at}.id: duplicate id ${c.id}`);
    else if (orders.has(c.audit.order))
      errors.push(
        `${at}.audit.order: duplicate order ${c.audit.order}, also ${orders.get(c.audit.order)}`,
      );
    seen.add(c.id);
    if (!orders.has(c.audit.order)) orders.set(c.audit.order, c.id);
    listed(`${at}.types`, types, c.types, (t) => `no type file reference/types/${t}.md`);
    for (const [j, s] of c.spokes.entries()) file(`${at}.spokes[${j}].path`, s.path);
    for (const [j, p] of c.recipes.entries()) file(`${at}.recipes[${j}]`, p);
    listed(
      `${at}.routing_concerns`,
      routed,
      c.routing_concerns,
      (r) => `no routing.json concern ${r}`,
    );
    const { procedure } = c.audit;
    if (procedure !== null && typeof procedure !== "string")
      errors.push(`${at}.audit.procedure: must be null or a path`);
    else if (procedure !== null) file(`${at}.audit.procedure`, procedure);
  });
  return errors;
}
