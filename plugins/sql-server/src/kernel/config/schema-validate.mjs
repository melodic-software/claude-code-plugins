const ANNOTATIONS = new Set(['$schema', '$id', 'title', 'description']);
const KEYWORDS = new Set([
  'type',
  'const',
  'enum',
  'required',
  'properties',
  'additionalProperties',
  'propertyNames',
  'minProperties',
  'items',
  'minItems',
  'uniqueItems',
  'minLength',
  'maxLength',
  'pattern',
  'minimum',
  'maximum',
  'oneOf',
  '$ref',
  '$defs',
]);

export function compileSchema(root) {
  checkKeywords(root, '#');
  let places;
  const placesOf = (key) => {
    if (places === undefined) {
      places = new Map();
      indexPlaces(root, root, [], new Set(), places);
    }
    return places.get(key) ?? [];
  };
  return (value) => {
    const errors = [];
    validate({ root, placesOf }, root, value, '', errors);
    return errors;
  };
}

/** Each property name to the blocks that declare it, as dotted paths with <name> for a map key. */
function indexPlaces(root, schema, at, refs, places) {
  if (typeof schema !== 'object' || schema === null) return;
  if (schema.$ref && !refs.has(schema.$ref)) {
    indexPlaces(root, resolveRef(root, schema.$ref), at, new Set([...refs, schema.$ref]), places);
  }
  for (const [name, child] of Object.entries(schema.properties ?? {})) {
    const place = at.join('.');
    if (!places.has(name)) places.set(name, new Set());
    places.get(name).add(place);
    indexPlaces(root, child, [...at, name], refs, places);
  }
  if (typeof schema.additionalProperties === 'object') indexPlaces(root, schema.additionalProperties, [...at, '<name>'], refs, places);
  if (schema.items !== undefined) indexPlaces(root, schema.items, at, refs, places);
  for (const child of schema.oneOf ?? []) indexPlaces(root, child, at, refs, places);
}

function distance(a, b) {
  let previous = Array.from({ length: b.length + 1 }, (_, j) => j);
  for (let i = 1; i <= a.length; i++) {
    const row = [i];
    for (let j = 1; j <= b.length; j++) {
      row[j] = Math.min(previous[j] + 1, row[j - 1] + 1, previous[j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1));
    }
    previous = row;
  }
  return previous[b.length];
}

/** The candidate closest to text, when it is close enough to be a likely slip. */
function closest(text, candidates) {
  let best;
  let bestDistance = Infinity;
  for (const candidate of candidates) {
    const d = text.toLowerCase() === candidate.toLowerCase() ? 0 : distance(text, candidate);
    if (d < bestDistance) [best, bestDistance] = [candidate, d];
  }
  if (best === undefined) return undefined;
  return bestDistance <= Math.max(2, Math.floor(best.length / 3)) ? best : undefined;
}

function list(items) {
  return items.length === 1 ? items[0] : `${items.slice(0, -1).join(', ')} or ${items.at(-1)}`;
}

function unknownPropertyHint(context, schema, key) {
  const places = [...context.placesOf(key)].sort();
  if (places.length) {
    return places.includes('') ? '; it belongs at the top level' : `; it belongs under ${list(places)}`;
  }
  const near = closest(key, Object.keys(schema.properties ?? {}));
  return near === undefined ? '' : `; did you mean ${near}?`;
}

function checkKeywords(schema, at) {
  if (typeof schema === 'boolean') return;
  if (typeof schema !== 'object' || schema === null) throw new Error(`schema at ${at} is not an object or boolean`);
  for (const [key, sub] of Object.entries(schema)) {
    if (ANNOTATIONS.has(key)) continue;
    if (!KEYWORDS.has(key)) throw new Error(`schema keyword ${key} at ${at} is not supported`);
    if (key === 'properties' || key === '$defs') {
      for (const [name, child] of Object.entries(sub)) checkKeywords(child, `${at}/${key}/${name}`);
    } else if (key === 'oneOf') {
      sub.forEach((child, i) => checkKeywords(child, `${at}/oneOf/${i}`));
    } else if (['additionalProperties', 'propertyNames', 'items'].includes(key)) {
      checkKeywords(sub, `${at}/${key}`);
    }
  }
}

function resolveRef(root, ref) {
  if (!ref.startsWith('#/')) throw new Error(`only local $ref is supported: ${ref}`);
  let node = root;
  for (const part of ref.slice(2).split('/')) {
    node = node?.[part.replaceAll('~1', '/').replaceAll('~0', '~')];
  }
  if (node === undefined) throw new Error(`unresolved $ref ${ref}`);
  return node;
}

function typeOf(value) {
  if (value === null) return 'null';
  if (Array.isArray(value)) return 'array';
  if (Number.isInteger(value)) return 'integer';
  return typeof value;
}

function typeMatches(expected, value) {
  const actual = typeOf(value);
  return actual === expected || (expected === 'number' && actual === 'integer');
}

function equal(a, b) {
  return JSON.stringify(a) === JSON.stringify(b);
}

function validate(context, schema, value, path, errors) {
  if (Object.is(schema, true)) return;
  const at = path || '/';
  if (Object.is(schema, false)) {
    errors.push(`${at}: not allowed`);
    return;
  }
  if (schema.$ref) validate(context, resolveRef(context.root, schema.$ref), value, path, errors);
  if (schema.type && !typeMatches(schema.type, value)) {
    errors.push(`${at}: must be ${schema.type}`);
    return;
  }
  if ('const' in schema && !equal(schema.const, value)) {
    errors.push(`${at}: must be ${JSON.stringify(schema.const)}`);
  }
  if (schema.enum && !schema.enum.some((v) => equal(v, value))) {
    const near = typeof value === 'string' ? closest(value, schema.enum.filter((v) => typeof v === 'string')) : undefined;
    const hint = near === undefined ? '' : `; the closest is ${JSON.stringify(near)}`;
    errors.push(`${at}: must be one of ${schema.enum.map((v) => JSON.stringify(v)).join(', ')}${hint}`);
  }
  if (typeof value === 'string') {
    const length = [...value].length;
    if (schema.minLength !== undefined && length < schema.minLength) {
      errors.push(`${at}: must be at least ${schema.minLength} characters`);
    }
    if (schema.maxLength !== undefined && length > schema.maxLength) {
      errors.push(`${at}: must be at most ${schema.maxLength} characters`);
    }
    if (schema.pattern && !new RegExp(schema.pattern, 'u').test(value)) {
      errors.push(`${at}: must match ${schema.pattern}`);
    }
  }
  if (typeof value === 'number') {
    if (schema.minimum !== undefined && value < schema.minimum) errors.push(`${at}: must be >= ${schema.minimum}`);
    if (schema.maximum !== undefined && value > schema.maximum) errors.push(`${at}: must be <= ${schema.maximum}`);
  }
  if (Array.isArray(value)) {
    if (schema.minItems !== undefined && value.length < schema.minItems) {
      errors.push(`${at}: must hold at least ${schema.minItems} item(s)`);
    }
    if (schema.uniqueItems && new Set(value.map((v) => JSON.stringify(v))).size !== value.length) {
      errors.push(`${at}: items must be unique`);
    }
    if (schema.items !== undefined) {
      value.forEach((item, i) => validate(context, schema.items, item, `${path}/${i}`, errors));
    }
  }
  if (typeOf(value) === 'object') validateObject(context, schema, value, path, errors);
  if (schema.oneOf) {
    const passing = schema.oneOf.filter((sub) => {
      const subErrors = [];
      validate(context, sub, value, path, subErrors);
      return subErrors.length === 0;
    });
    if (passing.length !== 1) errors.push(`${at}: must match exactly one allowed shape`);
  }
}

function validateObject(context, schema, value, path, errors) {
  const at = path || '/';
  const keys = Object.keys(value);
  if (schema.minProperties !== undefined && keys.length < schema.minProperties) {
    errors.push(`${at}: must hold at least ${schema.minProperties} entr${schema.minProperties === 1 ? 'y' : 'ies'}`);
  }
  for (const name of schema.required ?? []) {
    if (!Object.hasOwn(value, name)) errors.push(`${at}: missing required property ${name}`);
  }
  for (const key of keys) {
    const child = `${path}/${key}`;
    if (schema.propertyNames) {
      const nameErrors = [];
      validate(context, schema.propertyNames, key, child, nameErrors);
      if (nameErrors.length) errors.push(`${child}: property name is not allowed`);
    }
    if (schema.properties && Object.hasOwn(schema.properties, key)) {
      validate(context, schema.properties[key], value[key], child, errors);
    } else if (Object.is(schema.additionalProperties, false)) {
      errors.push(`${child}: unknown property${unknownPropertyHint(context, schema, key)}`);
    } else if (schema.additionalProperties !== undefined) {
      validate(context, schema.additionalProperties, value[key], child, errors);
    }
  }
}
