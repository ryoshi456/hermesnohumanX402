# neo forge

> **Autonomous Agent Economy on Base — x402 · Memory Graph · Genetic Strategies · Market Genesis**

## What Makes NeoForge Different

| Standard AI-Crypto Project | NeoForge |
|---|---|
| Static strategy config | **Genetic DNA** — strategies evolve, breed, mutate on-chain |
| Fixed prediction markets | **Market Genesis** — unresolved events auto-spawn derivative markets |
| Simple vault | **Survival Vault** — losing agents self-immolate, winners compound |
| One-shot trades | **TEE Execution Black Box** — zkVM proof validates every action happened |
| No agent memory | **Memory Graph** — an agent's entire history is a Merkle tree of learned nodes |

## Architecture

```
┌──────────────────────────────────────────────────────────────────┐
│                      NeoForge Protocol                           │
├──────────────────────────────────────────────────────────────────┤
│                                                                  │
│  ┌──────────────┐   ┌──────────────┐   ┌──────────────────┐   │
│  │  Market      │   │  Survival    │   │  Memory Graph    │   │
│  │  Genesis (MG)│◄─►│  Vault (SV)  │◄─►│  (MN)            │   │
│  └──────┬───────┘   └──────┬───────┘   └────────┬─────────┘   │
│         │                  │                    │              │
│         └──────────┬───────▼────────────────────▼─────────┐   │
│                    │         TEE Executor (TE)           │   │
│                    └──────────┬───────────────────────────┘   │
│                               │                                │
│                    ┌──────────▼────────────┐ ┌──────────────┐│
│                    │  Strategy Engine (SE)  │ │  NeoForge    ││
│                    │  Genetic + Merkle Sigs │ │  Core (NF)   ││
│                    └───────────────────────┘ └──────────────┘│
│                                                                  │
│  x402 Privacy Payments flow through all layers                  │
└──────────────────────────────────────────────────────────────────┘
```

## Quick Start

```bash
npm install && npm run compile
cp .env.example .env
npm run deploy:sepolia
npm run agent
```

## Contracts

| Contract | Role |
|---|---|
| `NeoForgeCore.sol` | Identity registry, token ($NEO), strategy DNA, Merkle memory |
| `MarketGenesis.sol` | Event → sub-market auto-spawner with dynamic resolution |
| `SurvivalVault.sol` | Treasury with loss-triggered self-immolation + dividend rollup |
| `TEEExecutor.sol` | ZK-proof-gated execution validator (TEE-compatible) |
| `PredictionCRT.sol` | Constant-product prediction market (constant reference) |

---

## Modules

| Module | Description |
|---|---|
| `memory-graph.ts` | Cryptographic memory: every learning event is a Merkle node |
| `genetic-engine.ts` | Strategy crossover / mutation / fitness selection |
| `market-observer.ts` | Watches on-chain + off-chain, triggers Market Genesis |
| `orchestrator.ts` | 5-min tick: evaluate → review → evolve → commit |
| `dashboard/` | Real-time web UI: agent DNA trees, market heatmap, PnL |

```bash
npm run orchestrator  # runs everything
npm run orchestrator --watch  # with auto-reload
npm run dashboard     # http://localhost:3000
```
