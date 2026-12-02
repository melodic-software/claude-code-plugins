import { compileSchema } from './schema-validate.mjs';
import { validateSemantics } from './semantics.mjs';

const SCHEMA_VERSION = 1;

export class ConfigError extends Error {
  constructor(message) {
    super(message);
    this.name = 'ConfigError';
  }
}

const PASSWORD_KEY = /^(password|passwd|pwd)$/i;
const CONNECTION_STRING_KEY = /^(connection_?string|conn_?str)$/i;
const PASSWORD_PAIR = /(^|[;\s])(password|passwd|pwd)\s*=/i;
const CONNECTION_STRING_PAIR =
  /(^|;)\s*(server|data source|addr|address|network address|initial catalog|database|user id|uid|authentication)\s*=/i;
const CONNECTION_URL = /^(jdbc:)?(sqlserver|mssql):\/\//i;

function refuseLiterals(node, path) {
  if (Array.isArray(node)) {
    node.forEach((item, i) => refuseLiterals(item, `${path}/${i}`));
    return;
  }
  if (typeof node === 'string') {
    if (PASSWORD_PAIR.test(node)) throw new ConfigError(`${path}: holds a literal password; name an environment variable instead`);
    if (CONNECTION_STRING_PAIR.test(node) || CONNECTION_URL.test(node)) {
      throw new ConfigError(`${path}: holds a literal connection string; give server, port and databases as separate properties`);
    }
    return;
  }
  if (typeof node !== 'object' || node === null) return;
  for (const [key, value] of Object.entries(node)) {
    const at = `${path}/${key}`;
    if (PASSWORD_KEY.test(key) && (typeof value !== 'object' || value === null || Array.isArray(value))) {
      throw new ConfigError(`${at}: holds a literal password; use { "env": "<VARIABLE>" }`);
    }
    if (CONNECTION_STRING_KEY.test(key)) {
      throw new ConfigError(`${at}: a literal connection string is not allowed; give server, port and databases as separate properties`);
    }
    refuseLiterals(value, at);
  }
}

/** @param {object} schema The parsed config.v1.schema.json. */
export function createConfigParser(schema) {
  const validateV1 = compileSchema(schema);
  return (config) => {
    if (typeof config !== 'object' || config === null || Array.isArray(config)) {
      throw new ConfigError('the config must be a JSON object');
    }
    if (!Object.hasOwn(config, 'schemaVersion')) throw new ConfigError('missing schemaVersion');
    if (config.schemaVersion !== SCHEMA_VERSION) {
      throw new ConfigError(`unsupported schemaVersion; this plugin reads schemaVersion ${SCHEMA_VERSION}`);
    }
    refuseLiterals(config, '');
    const errors = validateV1(config);
    if (errors.length) throw new ConfigError(`the config does not match config.v1.schema.json:\n${errors.join('\n')}`);
    const broken = validateSemantics(config);
    if (broken.length) throw new ConfigError(`the config breaks a rule across its keys:\n${broken.join('\n')}`);
    return config;
  };
}

/**
 * Config file text to a value: a leading UTF-8 byte order mark is dropped, and CRLF
 * line ends parse as LF ones do. A parse failure never quotes the text.
 *
 * @param {string} text
 * @param {string} source How the error names the file.
 */
export function parseConfigText(text, source) {
  try {
    return JSON.parse(text.startsWith('\uFEFF') ? text.slice(1) : text);
  } catch {
    throw new ConfigError(`cannot parse ${source}: it is not valid JSON`);
  }
}
