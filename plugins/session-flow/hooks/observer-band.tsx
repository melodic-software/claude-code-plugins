import type { EngineInterface } from "claude-code";

import { type Category, type Finding, fixHow, fixLabel, type Route } from "./observer-live.js";
import type { Card } from "./observer-machine.js";

type Elements = ReturnType<EngineInterface["ui"]["resolve"]>;
export type BandActions = {
  noted: () => unknown;
  send: () => unknown;
  dispute: () => unknown;
  why: () => unknown;
  dismiss: () => unknown;
  notRelevant: () => unknown;
};

export const OFF_HINT =
  "pause: /observer off · for good: observer_step_check, observer_turn_end_check in /plugin configure session-flow";

export type Tier = { color?: "warning"; dimColor?: true; word?: string };

const TIERS: Readonly<Record<Route, Tier>> = {
  now: { color: "warning", word: "urgent" },
  next: {},
  digest: { dimColor: true, word: "minor" },
  band: { dimColor: true },
};

export const tierOf = (category: Category, route: Route): Tier =>
  category === "harness" ? { dimColor: true } : TIERS[route];

const paint = ({ color, dimColor }: Tier) => ({
  ...(color ? { color } : {}),
  ...(dimColor ? { dimColor } : {}),
});

export type AskedActions = {
  helpful: () => unknown;
  notRelevant: () => unknown;
  unclear: () => unknown;
  turnOff: () => unknown;
  close: () => unknown;
};

export const askedRow = (ui: Elements, icon: string, act: AskedActions) => {
  const { Box, Button, Text } = ui;
  return (
    <Box gap={2}>
      <Text dimColor>
        <Text>{icon} </Text>
        observer · Dismissed.
      </Text>
      <Button key="helpful" hotkey="5" label="That was helpful" plain onPress={act.helpful} />
      <Button key="not-relevant" hotkey="6" label="Not relevant" plain onPress={act.notRelevant} />
      <Button key="unclear" hotkey="7" label="Couldn't understand" plain onPress={act.unclear} />
      <Button key="turn-off" hotkey="8" label="Turn off checks" plain onPress={act.turnOff} />
      <Button key="close" hotkey="c" label="Close" plain dimColor onPress={act.close} />
    </Box>
  );
};

const details = (ui: Elements, f: Finding, cost: string) => {
  const { Box, Text } = ui;
  return (
    <Box flexDirection="column" paddingLeft={2}>
      <Text wrap="wrap">{f.finding}</Text>
      <Text wrap="wrap">
        <Text dimColor>Rule: </Text>
        {f.rule}
      </Text>
      <Text wrap="wrap">
        <Text dimColor>Evidence: </Text>
        {f.evidence || "not given"}
      </Text>
      {f.fix ? (
        <Text wrap="wrap">
          <Text dimColor>{fixLabel(f.fix)}: </Text>
          {fixHow(f.fix)}
        </Text>
      ) : null}
      <Text dimColor wrap="truncate">
        {cost}
      </Text>
      <Text dimColor wrap="truncate">
        {OFF_HINT}
      </Text>
    </Box>
  );
};

export const band = (ui: Elements, icon: string, card: Card, cost: string, act: BandActions) => {
  const { Box, Button, Text } = ui;
  const f = card.finding;
  const tier = tierOf(f.category, card.route);
  const receipt = card.sent === undefined ? (card.queued ? "queued" : undefined) : "sent";
  return (
    <Box flexDirection="column">
      <Text wrap="truncate">
        <Text {...paint(tier)}>{icon} </Text>
        <Text dimColor>observer · {receipt === undefined ? "" : `${receipt} · `}</Text>
        {tier.word ? <Text {...paint(tier)}>{tier.word}</Text> : null}
        {tier.word ? <Text dimColor> · </Text> : null}
        <Text {...paint(tier)}>{f.category}</Text>
        {receipt === undefined ? <Text dimColor> ({card.source})</Text> : null}
        <Text> · {f.finding}</Text>
      </Text>
      {card.isOpen ? details(ui, f, cost) : null}
      {receipt === undefined ? (
        <Box gap={2}>
          <Button key="send" hotkey="5" label="Send to Claude" plain onPress={act.send} />
          <Button key="noted" hotkey="6" label="Noted" plain onPress={act.noted} />
          <Button key="dispute" hotkey="7" label="Dispute" plain onPress={act.dispute} />
          <Button
            key="why"
            hotkey="8"
            label={card.isOpen ? "Hide" : "Why"}
            plain
            onPress={act.why}
          />
          <Button key="dismiss" hotkey="9" label="Dismiss" plain dimColor onPress={act.dismiss} />
        </Box>
      ) : (
        <Box gap={2}>
          <Button
            key="not-relevant"
            hotkey="6"
            label="Not relevant"
            plain
            onPress={act.notRelevant}
          />
          <Button
            key="why"
            hotkey="8"
            label={card.isOpen ? "Hide" : "Details"}
            plain
            onPress={act.why}
          />
          <Button key="dismiss" hotkey="9" label="Dismiss" plain dimColor onPress={act.dismiss} />
        </Box>
      )}
    </Box>
  );
};
