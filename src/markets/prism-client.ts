/**
 * PrismClient
 *
 * NeoForge real-time data layer: sources hyper-granular signals across
 * crypto-native, traditional macro, and on-chain data feeds.
 *
 * The PrismScore is an equilibrium signal: positive = long bias,
 * negative = short bias. The absolute value is the confidence 0..1.
 *
 * Replace the stub PRISM_ENDPOINTS with actual API endpoints in production.
 */
import axios from "axios";

export interface PrismSignal {
  action:      "LONG" | "SHORT" | "NEUTRAL";
  confidence:  number;    // 0..1
  sources:     string[];  // source identifiers for audit trail
}

const PRISM_ENDPOINTS = {
  cryptoNews: "https://api.prism.example/v1/crypto-news",
  macro:      "https://api.prism.example/v1/macro",
  onchain:    "https://api.prism.example/v1/on-chain",
};

export default class PrismClient {
  constructor(private apiKey: string) {}

  private async fetch(url: string): Promise<{ score: number; source: string }> {
    try {
      const { data } = await axios.get(url, {
        headers: { Authorization: `Bearer ${this.apiKey}` },
      });
      return {
        score:   data.normalized_score ?? 0,
        source: data.source ?? "unknown",
      };
    } catch (e) {
      console.error(`[PrismClient] error fetching ${url}`, (e as Error).message);
      return { score: 0, source: "offline" };
    }
  }

  /** Combine all sources into a single equilibrium signal. */
  async getCombinedSignal(_context: string): Promise<PrismSignal> {
    const [crypto, macro, onchain] = await Promise.all([
      this.fetch(PRISM_ENDPOINTS.cryptoNews),
      this.fetch(PRISM_ENDPOINTS.macro),
      this.fetch(PRISM_ENDPOINTS.onchain),
    ]);

    const composite  = (crypto.score + macro.score + onchain.score) / 3;
    const confidence = Math.abs(composite);

    return {
      action:      confidence > 0.6 ? "LONG" : confidence < -0.6 ? "SHORT" : "NEUTRAL",
      confidence,
      sources:     [crypto.source, macro.source, onchain.source],
    };
  }
}