/** Genetic strategy engine: mutate · crossover · fitness-score */
import type { StrategyDNA } from "../types/neo-forge.ts";

export interface GeneSpec {
  riskTolerance:     number;   // 1-100
  horizonDays:       number;   // 1-365
  leverageBias:      number;   // 1-100
  maxConcurrentPositions: number;
  stopLossBps:       number;   // 1-10000
  takeProfitBps:     number;
  rebalanceIntervalBlocks: number;
  predictionConfidenceThreshold: number;  // 1-100
}

const DEFAULT: GeneSpec = {
  riskTolerance:  30, horizonDays: 7, leverageBias: 20,
  maxConcurrentPositions: 3, stopLossBps: 500, takeProfitBps: 2000,
  rebalanceIntervalBlocks: 7200, predictionConfidenceThreshold: 60,
};

function mutate(value: number, fraction: number, lo: number, hi: number): number {
  const dir  = Math.random() < 0.5 ? -1 : +1;
  const step = Math.max(1, Math.floor((hi - lo) * fraction * Math.random()));
  return Math.min(hi, Math.max(lo, value + dir * step));
}

/** Create mutated offspring from a parent DNA. fitness 0-100 controls mutation rate. */
export function createOffspring(parent: StrategyDNA, fitness: number): StrategyDNA {
  const rate = 0.1 + (1 - fitness / 100) * 0.4;       // 10%..50%
  return {
    riskTolerance:  mutate(parent.riskTolerance,  rate, 1,  100),
    horizonDays:    mutate(parent.horizonDays,    rate, 1,  365),
    leverageBias:   mutate(parent.leverageBias,   rate, 1,  100),
    ancestor:       parent.ancestor,
    mutationFlags:  Date.now() << 16,
    totalForkCount: 0, liveDescendants: 0,
  } as StrategyDNA;
}

/** Crossover two parents — pick params from the fitter parent with 70% probability. */
export function crossover(a: StrategyDNA, fa: number, b: StrategyDNA, fb: number): StrategyDNA {
  const pickA = Math.random() < fa / (fa + fb);
  const donor = pickA ? a : b;
  const child = { ...donor, ancestor: pickA ? a.ancestor : b.ancestor } as StrategyDNA;
  if (Math.random() < 0.2) {
    child.leverageBias = Math.round((a.leverageBias + b.leverageBias) / 2); // blend
  }
  return child;
}

/** 30-day fitness: P&L / max-drawdown ratio, clamped 0-100. */
export function fitnessScore(pnl30dUsdc: number, maxDrawdownBps: number): number {
  if (maxDrawdownBps === 0) return 0;
  const sharpe = pnl30dUsdc / (maxDrawdownBps / 10_000);
  return Math.min(100, Math.max(0, Math.round(sharpe * 10)));
}