import yaml from "js-yaml";
import * as fs  from "fs";

export interface AgentConfig {
  agent: {
    name:        string;
    version:     string;
    llm:         string;
    maxLoopSteps: number;
  };
  base: {
    rpcUrl:        string;
    chainId:       number;
    usdcAddress:   string;
    aerodromeRouter: string;
    x402Endpoint:  string;
  };
  vault: {
    address:      string;
    thresholdSigs: number;
  };
  agents: {
    trader:  { enabled: boolean; maxTradeUsdc: number; strategies: string[] };
    creator: { enabled: boolean; platforms: string[] };
  };
  logging: { level: string };
}

export const config: AgentConfig = yaml.load(
  fs.readFileSync("config/config.yaml", "utf8")
) as AgentConfig;
