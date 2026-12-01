export class ToolInputError extends Error {
  constructor(message) {
    super(message);
    this.name = 'ToolInputError';
  }
}

export const WRITE_NOT_OPTED_IN =
  'this registration did not opt in to writes: start it with --write and an environment whose write block names a separate write login';
