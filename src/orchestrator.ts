// ── NeoForge Orchestrator ─────────────────────────────────────────────────────
// Fixed imports: types use .ts extension to satisfy Node >=22

import type { StrategyDNA }                         from "./types/neo-forge.ts";
import { AgentRegistry }                            from "./identity/agent-registry.ts";
import { MemoryGraph, MemoryNode }                  from "./storage/merkle-graph.ts";
import { MarketObserver }                           from "./markets/market-observer.ts";
import { PrismClient }                              from "./markets/prism-client.ts";
import TEEExecutor                                 from "./execution/tee-executor.ts";
import type { PrismSignal }                         from "./markets/prism-client.ts";
import { createOffspring, fitnessScore }            from "./markets/genetic-engine.ts";
import { Logger }                                   from "./ui/logger.ts";

// ── Scheduling ────────────────────────────────────────────────────────────────
const TICK_MS          = 5  * 60_000;
const DNA_MS           = 30 * 24 * 60_60_000; // 30 days
const DIVIDEND_MS      = 24 * 60_60_000;

let registry: AgentRegistry;
let memory:   MemoryGraph;
let observer: MarketObserver;
let tee:      TEEExecutor;
let thisAgent: any;

// ── Bootstrap ─────────────────────────────────────────────────────────────────
(async () => {
  Logger.info("[Orchestrator] NeoForge v1.0 — initializing…");
  // identity
  registry = new AgentRegistry(
    process.env.NEO_FORGE_CORE_ADDR!,
    process.env.BASE_RPC_URL!,
    process.env.TRADER_PK!
  );
  // surface — stub identity for demo
  thisAgent = { address: process.env.TRADER_ADDRESS, strategyDNA: { riskTolerance: 50, horizonDays: 7, leverageBias: 20, ancestor: "0x0", mutationFlags: 0 } };
  memory   = new MemoryGraph();
  observer = new MarketObserver(process.env.MARKET_GENESIS_ADDR!, process.env.BASE_RPC_URL!);
  tee      = new TEEExecutor(process.env.TEE_VALIDATOR_ADDR!, process.env.BASE_RPC_URL!, memory);
  prism    = new PrismClient(process.env.PRISM_API_KEY!);

  process.on("SIGINT", shutdown);

  setInterval(tradingLoop,    TICK_MS);
  setInterval(dnaReviewLoop,  DNA_MS);
  setInterval(dividendLoop,   DIVIDEND_MS);

  await tradingLoop(); // immediate first tick
  Logger.info("[Orchestrator] armed ✓ (tick=5min)");
})();

// ── Trading tick ──────────────────────────────────────────────────────────────
async function tradingLoop(): Promise<void> {
  try {
    Logger.info("[TradingLoop] — begin");
    const signals = await observer.scanUnresolved();
    for (const s of signals) {
      if (!observer.shouldSpawn(s)) return;
      const proof = memory.proof(0);
      await observer.spawnChild(s.parentId, "child question stub", 1000, proof).catch(() => {});
    }

    const signal: PrismSignal = await prism.getCombinedSignal("auto");
    const digest = ethers.keccak256(
      ethers.toUtf8Bytes(`neo-forge:execute:${Date.now()}:${signal.action}:${thisAgent.address}`)
    );
    const attestation = await tee.attest(digest);
    const txHash      = await tee.execute(digest, attestation, thisAgent.address, signal);
    memory.append(digest, +10, `signal:${signal.action}`);

    Logger.info(`[TradingLoop] — end (action=${signal.action} conf=${signal.confidence} tx=${txHash?.slice(0, 16)})`);
  } catch (err) {
    Logger.error("[TradingLoop]", err as any);
  }
}

// ── DNA Review tick (30-day window) ──────────────────────────────────────────
async function dnaReviewLoop(): Promise<void> {
  try {
    const score = fitnessScore(0, 1200);
    if (score >= 80) {
      const childDNA = createOffspring(thisAgent.strategyDNA, score);
      const forkTx   = await registry.fork(thisAgent.address, Date.now());
      Logger.info(`[DNAReview] score=${score} forked child DNA hash=${forkTx?.slice(0, 16) || "stub"}`);
    }
  } catch (err) {
    Logger.error("[DNAReview]", err as any);
  }
}

// ── Dividend tick ─────────────────────────────────────────────────────────────
function dividendLoop(): void { Logger.info("[DividendLoop] epoch tick"); }

// ── Shutdown ─────────────────────────────────────────────────────────────────
function shutdown(): void {
  Logger.info(`[Orchestrator] SIGINT — memory root = ${memory.root}`);
  process.exit(0);
}
