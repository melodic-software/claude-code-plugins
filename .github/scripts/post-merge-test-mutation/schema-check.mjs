export function violations(value, schema, at = "$") {
  if (schema.enum) return schema.enum.includes(value) ? [] : [`${at}: not one of ${schema.enum.join(", ")}`];
  if (schema.type === "string") {
    if (typeof value !== "string") return [`${at}: not a string`];
    if (value.length > schema.maxLength) return [`${at}: longer than ${schema.maxLength}`];
    if (schema.pattern && !new RegExp(schema.pattern).test(value)) return [`${at}: does not match ${schema.pattern}`];
    return [];
  }
  if (schema.type === "integer") {
    return Number.isSafeInteger(value) && value >= schema.minimum ? [] : [`${at}: not an integer of at least ${schema.minimum}`];
  }
  if (schema.type === "array") {
    if (!Array.isArray(value)) return [`${at}: not an array`];
    if (value.length > schema.maxItems) return [`${at}: more than ${schema.maxItems} items`];
    return value.flatMap((item, index) => violations(item, schema.items, `${at}[${index}]`));
  }
  if (value === null || typeof value !== "object" || Array.isArray(value)) return [`${at}: not an object`];
  return [
    ...schema.required.filter((key) => !Object.hasOwn(value, key)).map((key) => `${at}.${key}: missing`),
    ...(Object.keys(value).some((key) => !Object.hasOwn(schema.properties, key)) ? [`${at}: has a property the schema does not list`] : []),
    ...Object.entries(value)
      .filter(([key]) => Object.hasOwn(schema.properties, key))
      .flatMap(([key, item]) => violations(item, schema.properties[key], `${at}.${key}`)),
  ];
}
