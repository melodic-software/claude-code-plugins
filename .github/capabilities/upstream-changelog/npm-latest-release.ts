export const NPM_LATEST_URL = "https://registry.npmjs.org/@anthropic-ai/claude-code/latest";
export const NPM_FETCH_TIMEOUT_MS = 15_000;

export type NpmLatestReleaseResult =
  | { readonly ok: true; readonly version: string }
  | { readonly ok: false; readonly reason: "http"; readonly status: number }
  | { readonly ok: false; readonly reason: "error"; readonly error: unknown };

export async function readLatestClaudeCodeRelease(
  fetchImpl: typeof fetch = globalThis.fetch,
): Promise<NpmLatestReleaseResult> {
  try {
    const response = await fetchImpl(NPM_LATEST_URL, {
      signal: AbortSignal.timeout(NPM_FETCH_TIMEOUT_MS),
    });
    if (!response.ok) {
      return { ok: false, reason: "http", status: response.status };
    }
    const payload = (await response.json()) as { version?: unknown };
    return {
      ok: true,
      version: typeof payload.version === "string" ? payload.version : "",
    };
  } catch (error) {
    return { ok: false, reason: "error", error };
  }
}
