import type { MiroApi, MiroLowlevelApi } from "@mirohq/miro-api";
// biome-ignore lint/correctness/noUnresolvedImports: the MCP SDK uses wildcard subpath exports (./*) which Biome cannot resolve; both tsc and Node runtime resolve correctly.
import { Client } from "@modelcontextprotocol/sdk/client/index.js";
// biome-ignore lint/correctness/noUnresolvedImports: the MCP SDK uses wildcard subpath exports (./*) which Biome cannot resolve; both tsc and Node runtime resolve correctly.
import { InMemoryTransport } from "@modelcontextprotocol/sdk/inMemory.js";
// biome-ignore lint/correctness/noUnresolvedImports: the MCP SDK uses wildcard subpath exports (./*) which Biome cannot resolve; both tsc and Node runtime resolve correctly.
import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { describe, expect, it } from "vitest";

import { registerBoardTools } from "./boards.ts";
import { registerFrameTools } from "./frames.ts";
import { registerOverlapTools } from "./overlaps.ts";
import { registerStickyNoteTools } from "./sticky-notes.ts";

function countedSource(items: readonly unknown[]) {
  const source = {
    pulled: 0,
    query: undefined as unknown,
    async *read(query?: unknown) {
      source.query = query;
      for (const item of items) {
        source.pulled += 1;
        yield item;
      }
    },
  };
  return source;
}

async function callTool(api: unknown, name: string, args: Record<string, unknown>) {
  const server = new McpServer({ name: "test", version: "0.0.0" });
  const miroApi = api as MiroApi;
  registerBoardTools(server, miroApi, {} as MiroLowlevelApi);
  registerFrameTools(server, miroApi);
  registerOverlapTools(server, miroApi);
  registerStickyNoteTools(server, miroApi, {} as MiroLowlevelApi);
  const [clientSide, serverSide] = InMemoryTransport.createLinkedPair();
  const client = new Client({ name: "test-client", version: "0.0.0" });
  await Promise.all([server.connect(serverSide), client.connect(clientSide)]);
  const result = await client.callTool({ name, arguments: args });
  expect(result.isError).toBeFalsy();
  const [content] = result.content as Array<{ text: string }>;
  return JSON.parse(content?.text ?? "null");
}

const boardApi = (board: unknown) => ({ getBoard: async () => board });

describe("tools that page through Miro results", () => {
  it("miro_list_boards fills missing fields and stops at limit", async () => {
    const source = countedSource([{ id: "b1", name: "N", viewLink: "https://x/b1" }, {}, {}]);
    const boards = await callTool({ getAllBoards: source.read }, "miro_list_boards", { limit: 2 });
    expect(boards).toEqual([
      { id: "b1", name: "N", viewLink: "https://x/b1" },
      { id: "", name: "", viewLink: "" },
    ]);
    expect(source.pulled).toBe(2);
  });

  it("miro_list_board_items keeps data and position only when sent and stops at limit", async () => {
    const note = { id: "1", type: "sticky_note", data: { content: "A" }, position: { x: 1, y: 2 } };
    const source = countedSource([note, { id: "2", type: "shape", data: "x" }, note]);
    const items = await callTool(boardApi({ getAllItems: source.read }), "miro_list_board_items", {
      board_id: "b1",
      limit: 2,
    });
    expect(items).toEqual([note, { id: "2", type: "shape" }]);
    expect(source.pulled).toBe(2);
  });

  it("miro_list_board_items lists connectors with their ends and stops at limit", async () => {
    const source = countedSource([
      { id: "c1", type: "connector", startItem: { id: "1" }, endItem: { id: "2" } },
      { id: "c2" },
      { id: "c3" },
    ]);
    const items = await callTool(
      boardApi({ getAllConnectors: source.read }),
      "miro_list_board_items",
      { board_id: "b1", type: "connector", limit: 2 },
    );
    expect(items).toEqual([
      { id: "c1", type: "connector", startItemId: "1", endItemId: "2" },
      { id: "c2", type: "connector" },
    ]);
    expect(source.pulled).toBe(2);
  });

  it("miro_get_frame_items returns positions without content and stops at limit", async () => {
    const source = countedSource([
      { id: "1", type: "sticky_note", data: { content: "A" }, position: { x: 1, y: 2 } },
      { id: "2", type: "shape" },
      { id: "3", type: "shape" },
    ]);
    const items = await callTool(
      boardApi({ getItem: async () => ({ getAllItems: source.read }) }),
      "miro_get_frame_items",
      { board_id: "b1", frame_id: "f1", limit: 2 },
    );
    expect(items).toEqual([
      { id: "1", type: "sticky_note", position: { x: 1, y: 2 } },
      { id: "2", type: "shape" },
    ]);
    expect(source.pulled).toBe(2);
  });

  it("miro_detect_overlaps does not count notes without a position toward max_items", async () => {
    const source = countedSource([
      { id: "1", position: { x: 0 } },
      { id: "2", data: { content: "B" }, position: { x: 0, y: 0 } },
      { id: "3" },
      { position: { x: 10, y: 20 } },
      { id: "5", position: { x: 0, y: 0 } },
    ]);
    const report = await callTool(boardApi({ getAllItems: source.read }), "miro_detect_overlaps", {
      board_id: "b1",
      max_items: 2,
    });
    expect(report).toEqual({
      total_items: 2,
      overlap_count: 1,
      overlaps: [
        {
          a: { id: "2", content: "B", x: 0, y: 0 },
          b: { id: "", content: "", x: 10, y: 20 },
          dx: 10,
          dy: 20,
        },
      ],
    });
    expect(source.pulled).toBe(4);
  });

  it("miro_detect_overlaps compares notes only inside the same frame", async () => {
    const position = { x: 0, y: 0 };
    const source = countedSource([
      { id: "1", position, parent: { id: "f1" } },
      { id: "2", position, parent: { id: "f2" } },
      { id: "3", position },
      { id: "4", position, parent: { id: "f1" } },
    ]);
    const report = await callTool(boardApi({ getAllItems: source.read }), "miro_detect_overlaps", {
      board_id: "b1",
    });
    const note = { content: "", x: 0, y: 0 };
    expect(report.overlaps).toEqual([
      { a: { id: "1", ...note }, b: { id: "4", ...note }, dx: 0, dy: 0 },
    ]);
  });

  it("send Miro no item filter except the type", async () => {
    const source = countedSource([]);
    const api = boardApi({
      getAllItems: source.read,
      getItem: async () => ({ getAllItems: source.read }),
    });
    await callTool(api, "miro_list_board_items", { board_id: "b1", type: "shape", limit: 2 });
    expect(source.query).toEqual({ type: "shape" });
    await callTool(api, "miro_get_frame_items", { board_id: "b1", frame_id: "f1", limit: 2 });
    expect(source.query).toBeUndefined();
    await callTool(api, "miro_detect_overlaps", { board_id: "b1" });
    expect(source.query).toEqual({ type: "sticky_note" });
  });
});
