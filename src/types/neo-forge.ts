// core types for neo-forge — translated across TS / Solidity boundaries

// ── Strategy DNA ─────────────────────────────────────────────────────────────
export interface StrategyDNA {
  riskTolerance:   number;   // 1-100
  horizonDays:     number;   // 1-365
  leverageBias:    number;   // 1-100
  ancestor:        string;   // parent strategyHash
  mutationFlags:   number;   // bitmask of which params mutated in last fork
}

// ── Agent State ──────────────────────────────────────────────────────────────
export interface Agent {
  address:           string;
  strategyDNA:       StrategyDNA;
  cumulativePnlUsdc: number;     // can be negative
  stakeNEO:          number;
  fitnessScore30d:   number;     // 0-10 000
  rank:              number;     // percentile (1=best, 10000=worst)
  status:            "active" | "slashed" | "retired";
  memoryRoot:        string;     // Merkle root
}

// ── Memory Node ──────────────────────────────────────────────────────────────
export interface MemoryNode {
  leafHash:    string;
  sentiment:   number;   // -100 to +100
  sourceEvent: string;
  confirmedBy: number;   // how many subsequent events confirmed this
}

// ── Market ───────────────────────────────────────────────────────────────────
export interface Market {
  id:           number;
  parentId:     number | null;
  question:     string;
  mode:         "standard" | "spawned";
  liquidityUsdc:number;
  endBlock:     number;
  resolved:     boolean;
  outcome:      "YES" | "NO" | "INVALID" | null;
  spawnedCount: number;
}
