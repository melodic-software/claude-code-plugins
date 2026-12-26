export interface FileStat {
  readonly isFile: boolean;
  readonly isDirectory: boolean;
  readonly isSymbolicLink: boolean;
  readonly mode: number;
}

export interface FsPort {
  exists(relPath: string): boolean;
  lstat(relPath: string): FileStat | null;
  readFile(relPath: string): Uint8Array;
  readTextFile(relPath: string): string;
  writeFile(relPath: string, content: Uint8Array, mode?: number): void;
  copyFile(srcRelPath: string, destRelPath: string, mode?: number): void;
  mkdir(relPath: string): void;
  removeDir(relPath: string): void;
  listFiles(relDir: string): readonly string[];
  listDirs(relDir: string): readonly string[];
  listEntries?(relDir: string): readonly string[];
}

export interface GitTreeEntry {
  readonly relPath: string;
  readonly mode: string;
  readonly oid: string;
}

export interface GitPort {
  isGitRepo(): boolean;
  refExists(ref: string): boolean;
  revParse(ref: string): string | null;
  listTrackedFiles(relDir: string): readonly string[];
  listTreeAtRef(ref: string, subPath: string): readonly GitTreeEntry[];
  readBlobAtRef(ref: string, relPath: string): Uint8Array | null;
  readBlobsByOid?(oids: readonly string[]): ReadonlyMap<string, Uint8Array>;
}
