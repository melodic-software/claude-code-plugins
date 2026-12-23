import path from 'node:path';

/** @param {string} value a path that is absolute and names its own drive or share */
export const isFullWindowsPath = (value) => path.win32.isAbsolute(value) && !/^[\\/](?![\\/])/.test(value);

/**
 * @param {Record<string, string | undefined>} env
 * @returns {string | undefined} the System32 directory, or undefined when SystemRoot is not a full path
 */
export function system32Path(env) {
  const name = Object.keys(env).find((key) => key.toUpperCase() === 'SYSTEMROOT');
  const root = name === undefined ? undefined : env[name];
  return typeof root === 'string' && isFullWindowsPath(root) ? path.win32.join(root, 'System32') : undefined;
}
