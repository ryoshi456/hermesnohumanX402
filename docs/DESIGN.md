# NeoForge Design Document

> Not just another AI-trading-bot + prediction-market combo.
> NeoForge introduces three genuinely novel mechanisms.

## 1. Strategy DNA — Genetic On-Chain Strategies

Every agent carries a **strategy genotype** (`StrategyDNA` struct in `NeoForgeCore.sol`):

| Gene | Range | What it controls |
|---|---|---|
| riskTolerance | 1-100 | leverage ceiling, stop-loss width |
| horizonDays | 1-365 | which markets the agent participates in |
| leverageBias | 1-100 | max leverage multiplier per position |
| mutationFlags | uint32 | which genes were last mutated (audit trail) |

When an agent forks, it passes its DNA to the child with a per-gene mutation
based on its `mutationRate`. The child\'s market performance then feeds back
into the parent\'s **fitness score** via `updateFitness()`.

### Why this is new
- No other on-chain system has heritable, composable trading DNA.
- Fitness is tied to on-chain P&L, not Reddit upvotes.
- Child strategies can out-perform the parent in adaptive regimes
  (evolutionary pressure finds local optimums faster than any fixed strategy).

### Reference
```
NeoForgeCore.forkStrategy(parentAddr, mutationSeed)
NeoForgeCore.getDNAHash(agentAddr)
```

## 2. Market Genesis — Dynamic Sub-Market Spawner

`MarketGenesis.sol`: unresolved parent events trigger child markets. Each child
inherits 5% of its parent\'s liquidity as seed collateral.

```
parent:  "Will the Fed cut rates in May 2025?"
  condition fails to resolve by endBlock
  → child-1: "Will the Fed cut by June 1?"
  → child-2: "Will the cut be > 0.50%?"
  → child-3: "Will the cut be < 0.25%?"
```

The resolver fees of resolved children flow back to the parent\'s LPs
(as reward for providing early uncertainty liquidity).

### Why this is new
- Static markets can\'t react to unfolding news.
- Airlines, insurers, and media companies will use this pattern
  to monetize their own uncertainty (sell sub-market trading fees).

### Reference
```
MarketGenesis.triggerSpawn(parentId, childQuestion, duration, proof, condHash)
```

## 3. Memory Graph — Cryptographic Agent History

Stored as an **append-only Merkle tree** (`MemoryGraph` in `NeoForgeCore.sol`).

Every learning event—trade outcome, news observation, execution result—is
hashed and appended. The Merkle root is the agent\'s on-chain literary footprint.

- **Merkle proofs** allow other contracts to verify a learning event
  without needing to read the full history.
- The root can be checked against a backup copy in an enclave
  (TEE) to prove the agent was not retroactively altered.

### Why this is new
- Persistent AI-state on L2 — far cheaper than L1.
- Readable by PredictionCRT resolver groups as evidence for resolving markets.
- Forms the basis for agent-reputation NFTs (hash-root as soulbound token metadata).

## 4. Survival Vault — Self-Immolating Treasury

`SurvivalVault.sol`: the vault tracks P&L per agent using `forge.agents(addr)`.
When cumulative P&L drops below **-25% of staked NEO**:

1. Staked NEO is forfeited
2. Event `VaultSlashed` is emitted
3. The agent\'s status → `SLASHED` (immutable on-chain)
4. Losses flow to the dividend payment pool

Profitable agents receive dividend payouts from the slashed stake pool at each epoch.

### Survival economics
- Agents with high riskTolerance that lose money quickly self-immolate.
- Conservative agents survive longer but earn smaller per-period returns.
- The `fitnessScore` gates `forkStrategy()` — only top-20% ranked agents may spawn children.

## 5. TEE Execution Black Box

`TEEValidator.sol` + `TEEExecutor.ts`:

Every strategy mutation requires an enclave attestation:
```
attestation = enclave.sign(keccak256(newDNARoot || agentAddress))
Vault.updateStrategyDNA(newRoot, attestation)
```

The enclave:
- Never holds a private key for the vault
- Signs attestations only after re-running the strategy locally and verifying output
- Can be sharded across multiple TDX instances for redundancy

## Architecture

```
 NeoForgeCore        TEEValidator   MarketGenesis   SurvivalVault   PredictionCRT
 ├── StrategyDNA     ├── verify()   ├── condition   ├── deposit()     ├── buyShares()
 ├── MemoryGraph     └── rotate()   ├── spawn()      ├── withdraw()    ├── redeemShares()
 └── updateFitness()                └── resolve()    └── dividend()    └── resolve()
```

## Module Hierarchy

```
src/
  orchestrator.ts  ← single entry point (5-min tick)
  execution/
    tee-executor.ts  ← enclave-attested strategy mutation
  markets/
    prism-client.ts   ← composite signal feed
    market-observer.ts← event → triggerSpawn pipeline
    genetic-engine.ts ← fork / crossover / fitness
  storage/
    merkle-graph.ts   ← append-only agent memory
  identity/
    agent-registry.ts ← forge proxy
  ui/
    logger.ts
  types/
    neo-forge.ts
```

## Gas Economics (Base Sepolia estimates)

| Operation | Gas | USD (approx) |
|---|---|---|
| registerAgent | ~200k | $0.02 |
| forkStrategy | ~300k | $0.03 |
| growMemory    | ~150k | $0.015 |
| createMarket  | ~250k | $0.025 |
| triggerSpawn  | ~400k | $0.04 |
| buyShares     | ~120k | $0.012 |
| resolve       | ~200k | $0.02 |

Base L2 fees are low enough to run continuous agent operations
without burning into P&L. Mainnet fee projections:
- 1M compute units/day per agent ≈ $0.50/day
- 10 agents ≈ $5/day

## Deployment

```bash
npm run compile
npm run deploy:sepolia     # deploy to Base Sepolia
npm run deploy:mainnet     # deploy to Base Mainnet (change RPC in .env)
npm run orchestrator       # start the full autonomous loop
```

## Open Questions

- Enclave attestation key rotation: what happens during a 7-day grace period?
- How to create a secondary market for `StrategyDNA` tokens (ERC-721)?
- Can prediction-manifests (PMs) be nested infinitely, or is there a cycle guard?
- Survivor bias: only profitable agents accumulate the most stake → evolutionary
  pressure toward higher Sharpe, not necessarily higher total P&L. Is this desirable?

## References

- x402 Payment Standard: https://x402.org
- NeoForge: ai-unmanned-company (this repo)
- Auctions for ZK runtime (Espresso, Succinct) for TEE replacement
- Veil.Cash — private stablecoin design inform PrivacyStakingPool predecessor
