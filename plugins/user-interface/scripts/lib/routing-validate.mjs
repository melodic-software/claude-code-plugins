const show = (value) => {
  const text = JSON.stringify(value) ?? String(value);
  return text.length > 60 ? `${text.slice(0, 60)}...` : text;
};

const objectErrors = (s, value, at) => [
  ...(s.required ?? []).filter((k) => !(k in value)).map((k) => `${at}: missing ${k}`),
  ...Object.entries(value).flatMap(([k, v]) => {
    if (s.properties?.[k]) return validate(s.properties[k], v, `${at}.${k}`);
    return Object.is(s.additionalProperties, false) ? [`${at}: unknown key ${k}`] : [];
  }),
];

const arrayErrors = (s, value, at) => [
  ...(value.length < (s.minItems ?? 0) ? [`${at}: needs at least ${s.minItems} items`] : []),
  ...(s.uniqueItems && new Set(value).size !== value.length ? [`${at}: items must be unique`] : []),
  ...(s.items ? value.flatMap((v, i) => validate(s.items, v, `${at}[${i}]`)) : []),
];

const stringErrors = (s, value, at) => [
  ...(value.length < (s.minLength ?? 0) ? [`${at}: too short`] : []),
  ...(s.pattern && !new RegExp(s.pattern).test(value) ? [`${at}: must match ${s.pattern}`] : []),
];

const typeErrors = (s, value, at) => {
  if (Array.isArray(value)) return arrayErrors(s, value, at);
  if (typeof value === "string") return stringErrors(s, value, at);
  if (typeof value === "object" && value !== null) return objectErrors(s, value, at);
  return [];
};

const isWholeNumber = (value, minimum = Number.NEGATIVE_INFINITY) =>
  Number.isInteger(value) && value >= minimum;

const valueErrors = (s, value, at) => [
  ...("const" in s && value !== s.const ? [`${at}: must be ${s.const}`] : []),
  ...(s.enum && !s.enum.includes(value)
    ? [`${at}: must be one of ${s.enum.join(", ")}, got ${show(value)}`]
    : []),
];

const combinedErrors = (s, value, at) => {
  const errors = (s.allOf ?? []).flatMap((sub) => validate(sub, value, at));
  const branch = s.if && (validate(s.if, value, at).length === 0 ? s.then : s.else);
  if (branch) errors.push(...validate(branch, value, at));
  if (s.not && validate(s.not, value, at).length === 0)
    errors.push(`${at}: must not match a forbidden shape`);
  return errors;
};

const HAS_TYPE = {
  object: (value) => typeof value === "object" && value !== null && !Array.isArray(value),
  array: Array.isArray,
  string: (value) => typeof value === "string",
};
const TYPE_NAME = { object: "an object", array: "an array", string: "a string" };

export function validate(s, value, at = "$") {
  if (HAS_TYPE[s.type]?.(value) === false) return [`${at}: must be ${TYPE_NAME[s.type]}`];
  return [
    ...valueErrors(s, value, at),
    ...typeErrors(s, value, at),
    ...(s.type === "integer" && !isWholeNumber(value, s.minimum)
      ? [`${at}: must be an integer >= ${s.minimum}`]
      : []),
    ...combinedErrors(s, value, at),
  ];
}
