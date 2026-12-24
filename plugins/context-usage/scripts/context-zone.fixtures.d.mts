declare const cases: readonly {
  name: string;
  sid: string;
  now: number;
  snapshot: unknown;
  expect: string;
  dir?: string;
  plant?: Record<string, unknown>;
}[];
export default cases;
