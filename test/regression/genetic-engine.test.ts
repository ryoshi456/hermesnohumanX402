import { describe, it, expect } from "vitest";
import { createOffspring, fitnessScore } from "../../src/markets/genetic-engine.ts";
import type { StrategyDNA } from "../../src/types/neo-forge.ts";

const BASE_DNA: StrategyDNA = {
  riskTolerance: 30,
  horizonDays: 7,
  leverageBias: 20,
  ancestor: "0xdeadbeef",
  mutationFlags: 0,
  totalForkCount: 0,
  liveDescendants: 0,
};

describe("GeneticEngine", () => {
  it("offspring carries all genes", () => {
    const child = createOffspring(BASE_DNA, 90);
    expect(child.riskTolerance).toBeGreaterThanOrEqual(1);
    expect(child.riskTolerance).toBeLessThanOrEqual(100);
    expect(child.ancestor).toBe(BASE_DNA.ancestor);
  });

  it("higher fitness = lower mutation rate", () => {
    const many: number[] = [];
    for (let i = 0; i < 200; i++) many.push(createOffspring(BASE_DNA, 95).leverageBias);
    const std = (v: number[]) => {
      const m = v.reduce((a, b) => a + b, 0) / v.length;
      return Math.sqrt(v.reduce((a, b) => a + (b - m) ** 2, 0) / v.length);
    };
    expect(std(many)).toBeLessThan(4); // tight cluster around 20
  });

  it("fitnessScore maps positive P&L to >50", () => {
    const s = fitnessScore(10_000, 1200);  // +$10k with 12% maxDD
    expect(s).toBeGreaterThanOrEqual(50);
  });
});
