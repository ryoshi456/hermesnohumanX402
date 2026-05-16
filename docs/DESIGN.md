# System Design — Autonomous Agent Economy

## 1. Core Diagram

```
 User / DAO
    │
    ▼  delegates via vote
 Governance Multisig  (3/5 signers)
    │
    ▼  sends USDC
 ┌─────────────────────────────────────────────────┐
 │                VAULT                            │
 │  (treasury, multi-sig, daily caps per agent)   │
 └──────────┬──────────────────┬──────────────────┘
            │                  │
   ┌────────▼─────┐  ┌───────▼──────────┐
   │ Trader Agent │  │ Creator Agent    │
   │  (DeFi/AI     │  │  (content, LLM)  │
   │   strategies)│  │                  │
   └──────┬───────┘  └─────────┬────────┘
          │                    │
   ┌──────▼──────┐    ┌───────▼──────┐
   │ Aerodrome   │    │ x402 / API   │
   │ + PM Trades │    │  Payments    │
   └─────────────┘    └──────────────┘
```

## 2. x402 Payment Flow

```
 HTTP 402 Response (service)
 └─► Client (AI Agent) signs payload with wallet
      └─► x402Processor.settlePayment(payload, sig)
           └─► validates timestamp window
           └─► verifies EIP-191 signature
           └─► USDC moves to Vault
                └─► Trader / Creator unlocked
```

## 3. Prediction Market Mechanics

| Action | Constant |
|--------|---------|
| Trading fee      | 0.30% BPS     |
| LP reward fee    | 0.20% BPS     |
| Resolver reward  | 0.10% BPS     |
| AMM formula      | Uniswap V2    |

## 4. Risk Controls

| Risk | Mitigation |
|------|------------|
| Agent rug-pull  | Daily cap + 3/5 multi-sig required to move funds |
| Front-run / MEV | Private mempool relay + x402 privacy swap |
| Oracle evasion  | On-chain resolver 3/5 multi-sig + time-lock |
| Reentrancy      | OpenZeppelin `ReentrancyGuard` on all payable functions |
| Code freeze     | Self-fix loop → human review → single-commit merge |

## 5. Agent Job Queue

```
  Orchestrator
      │
      ├── [Trader Job]    ─>  TraderAgent.runOnce()
      ├── [EC2 Update]    ─>  deployViaSSH()  [TBD]
      ├── [Test Suite]    ─>  hardhat test  [TBD]
      └── [Auto-fix]      ─>  LLM → hardhat compile → test → patch → commit
```

## 6. Deployments

| Network | Contracts | Purpose |
|---------|-----------|---------|
| base sepolia | Vault + x402 + PM + Pool | dev / demo |
| base mainnet  | Same + Privacy Staking Pool | production |
