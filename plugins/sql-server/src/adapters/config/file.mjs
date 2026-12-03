import { readFileSync, realpathSync } from 'node:fs';
import { isAbsolute, relative, sep } from 'node:path';
import { ConfigError, createConfigParser, parseConfigText } from '../../kernel/config/model.mjs';

const parseConfig = createConfigParser(
  JSON.parse(readFileSync(new URL('../../../schemas/config.v1.schema.json', import.meta.url), 'utf8')),
);

function isInside(child, dir) {
  const rel = relative(dir, child);
  return rel === '' || (rel !== '..' && !rel.startsWith(`..${sep}`) && !isAbsolute(rel));
}

function realpath(path, failure) {
  try {
    return realpathSync.native(path);
  } catch (error) {
    throw new ConfigError(`${failure}: ${error.code ?? error.message}`);
  }
}

export function loadConfig(configPath, { projectDir = process.cwd() } = {}) {
  if (typeof configPath !== 'string' || configPath === '') throw new ConfigError('--config <path> is required');
  const file = realpath(configPath, `cannot read --config ${configPath}`);
  const project = realpath(projectDir, `cannot resolve the project directory ${projectDir}`);
  if (isInside(file, project)) {
    throw new ConfigError(
      `--config ${configPath} is inside the project directory, which the agent can write; keep the config outside it`,
    );
  }
  let text;
  try {
    text = readFileSync(file, 'utf8');
  } catch (error) {
    throw new ConfigError(`cannot read --config ${configPath}: ${error.code ?? error.message}`);
  }
  return parseConfig(parseConfigText(text, `--config ${configPath}`));
}
