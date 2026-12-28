import type { FsPort } from "./ports.ts";

export function hasSymlinkSegment(fs: FsPort, relPath: string): boolean {
  const segments = relPath.split("/").filter(Boolean);
  let current = "";
  for (const segment of segments) {
    current = current ? `${current}/${segment}` : segment;
    const stat = fs.lstat(current);
    if (stat?.isSymbolicLink) {
      return true;
    }
  }
  return false;
}

export function assertRegularFileNoSymlink(fs: FsPort, relPath: string): void {
  const stat = fs.lstat(relPath);
  if (stat === null || stat.isSymbolicLink || !stat.isFile || hasSymlinkSegment(fs, relPath)) {
    throw new Error(`${relPath} is not a regular file inside the checkout (no symbolic link)`);
  }
}
