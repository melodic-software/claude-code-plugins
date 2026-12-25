export type BedroomCard = {
  row?: string;
  placed?: number;
  inBand?: boolean;
  isAway?: boolean;
  seen?: number;
  said?: string;
  titles?: boolean;
  sounds?: boolean;
};

declare module "claude-code" {
  interface PluginState {
    themes: {
      "bedroom-card": Shaped<BedroomCard>;
      "bedroom-chain": number;
      "bedroom-mixer": number;
    };
  }
}
