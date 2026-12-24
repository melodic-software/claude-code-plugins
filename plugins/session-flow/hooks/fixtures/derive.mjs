import { readFileSync } from "node:fs";

const captured = JSON.parse(
  readFileSync(new URL("./agent-pretooluse.json", import.meta.url), "utf8"),
);

export const capturedEvent = () => structuredClone(captured);

export function withPrompt(prompt) {
  const event = capturedEvent();
  if (prompt === undefined) delete event.tool_input.prompt;
  else event.tool_input.prompt = prompt;
  return event;
}

export function asTool(toolName) {
  const event = capturedEvent();
  event.tool_name = toolName;
  return event;
}
