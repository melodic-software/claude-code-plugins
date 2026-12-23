import { isAbsolute, relative, sep } from 'node:path';

const FOLDS_CASE = process.platform === 'win32' || process.platform === 'darwin';

export const foldPath = (path) => (FOLDS_CASE ? path.toLowerCase() : path);

export function isInside(child, dir) {
  const rel = relative(dir, child);
  return rel === '' || (rel !== '..' && !rel.startsWith(`..${sep}`) && !isAbsolute(rel));
}

/** On POSIX, a directory the current user owns that grants no other user anything; Windows checks its ACL instead. */
export const ownedPrivately = (stats) => process.platform === 'win32' || (stats.uid === process.getuid?.() && (stats.mode & 0o077) === 0);
