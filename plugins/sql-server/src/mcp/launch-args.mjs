import { isAbsolute } from 'node:path';
import { parseArgs } from 'node:util';

export class UsageError extends Error {
  constructor(message) {
    super(message);
    this.name = 'UsageError';
  }
}

const USAGE =
  'usage: sql-server --config <path> --environment <name> [--environment <name> ...] [--write] [--no-approval] [--data-dir <absolute path>]';

/** @returns {{ configPath: string, environments: string[], write: boolean, approvalOptOut?: true, dataDir?: string }} */
export function parseRegistrationArgs(argv) {
  let values;
  try {
    ({ values } = parseArgs({
      args: argv,
      options: {
        config: { type: 'string' },
        environment: { type: 'string', multiple: true },
        write: { type: 'boolean' },
        'no-approval': { type: 'boolean' },
        'data-dir': { type: 'string' },
      },
      strict: true,
      allowPositionals: false,
    }));
  } catch (error) {
    throw new UsageError(`${error.message}\n${USAGE}`);
  }
  if (typeof values.config !== 'string' || values.config === '') throw new UsageError(`--config is required\n${USAGE}`);
  const environments = values.environment ?? [];
  if (environments.length === 0 || environments.some((name) => name === '')) throw new UsageError(`--environment is required\n${USAGE}`);
  const repeated = environments.find((name, i) => environments.indexOf(name) !== i);
  if (repeated !== undefined) throw new UsageError(`--environment ${repeated} is given more than once\n${USAGE}`);
  const dataDir = values['data-dir'];
  if (dataDir !== undefined && !isAbsolute(dataDir)) throw new UsageError(`--data-dir must be an absolute path\n${USAGE}`);
  return {
    configPath: values.config,
    environments,
    write: values.write === true,
    ...(values['no-approval'] === true ? { approvalOptOut: true } : {}),
    ...(dataDir === undefined ? {} : { dataDir }),
  };
}
