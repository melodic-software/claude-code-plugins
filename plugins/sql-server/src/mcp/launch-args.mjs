import { parseArgs } from 'node:util';

export class UsageError extends Error {
  constructor(message) {
    super(message);
    this.name = 'UsageError';
  }
}

export const USAGE = 'usage: sql-server --config <path> --environment <name> [--write]';

export function parseRegistrationArgs(argv) {
  let values;
  try {
    ({ values } = parseArgs({
      args: argv,
      options: { config: { type: 'string' }, environment: { type: 'string' }, write: { type: 'boolean' } },
      strict: true,
      allowPositionals: false,
    }));
  } catch (error) {
    throw new UsageError(`${error.message}\n${USAGE}`);
  }
  for (const name of ['config', 'environment']) {
    if (typeof values[name] !== 'string' || values[name] === '') throw new UsageError(`--${name} is required\n${USAGE}`);
  }
  return { configPath: values.config, environment: values.environment, write: values.write === true };
}
