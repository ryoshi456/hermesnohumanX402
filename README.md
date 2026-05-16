# Autonomous — AI 无人公司

> 基于 **Base 链 + x402 协议** 的 AI Agent 自动赚钱系统。
> 零人工干预 · 隐私支付 · 链上博弈

---

## 🗺️ 系统架构

```
┌─────────────────────────────────────────────────────────────────────┐
│                   Autonomous Agent Economy                          │
├─────────────────────────────────────────────────────────────────────┤
│                                                                     │
│  ┌──────────────┐    ┌──────────────┐    ┌──────────────┐        │
│  │  AI Brain    │◄──►│  x402 layer  │◄──►│  Base Chain  │        │
│  │  ( Orchestrator )  │  (Privacy    │    │  (Aerodrome  │        │
│  │              │    │   Payment)   │    │   DEX + MEV) │        │
│  └──────┬───────┘    └──────────────┘    └──────────────┘        │
│         │                                                             │
│  ┌──────▼──────────────────────────────────────┐                   │
│  │         Sub-Agents (Trader / Creator)         │                   │
│  └──────────────────────────────────────────────┘                   │
│                              │                                      │
│  ┌──────────────────────────▼──────────────────┐  ┌──────────────┐ │
│  │         Prediction Market (on-chain)         │  │  Wallet Vault│ │
│  └──────────────────────────────────────────────┘  └──────────────┘ │
│                                                                     │
└─────────────────────────────────────────────────────────────────────┘
```

---

## ✨ 核心功能

| 模块 | 状态 | 描述 |
|------|------|------|
| AI Agent Orchestrator | 🏗️ 架构设计中 | LLM 调度器，任务拆解 + 自我迭代 |
| Trader Agent | 🏗️ 架构设计中 | 链上 DEX 交易 + MEV + 套利 |
| Creator Agent | 🏗️ 架构设计中 | 内容生成 + 自动发布 |
| Prediction Market | 🏗️ 架构设计中 | 链上预测市场，Agent 自动参与 |
| x402 Payment Layer | 🏗️ 架构设计中 | HTTP 支付协议，稳定币隐私结算 |
| Wallet Vault | 🏗️ 架构设计中 | 多签 + 决策日志 |
| Dashboard UI | 🏗️ 架构设计中 | Web 控制面板 |

---

## 🛠 技术栈

- **Layer 2**: Base (Ethereum L2)
- **支付协议**: x402 (HTTP Pay-in-stablecoins)
- **DEX**: Aerodrome (Base 主 DEX)
- **智能合约**: Solidity ^0.8.24
- **Agent 框架**: LangChain / LlamaIndex (Node.js/Python)
- **预测市场**: 链上 AMM + 条件结算合约
- **前端**: Next.js 14 + Tailwind v4
- **存储**: IPFS (内容) + Pinata + The Graph

---

## 🚀 快速开始

```bash
# 1. 克隆
git clone https://github.com/YOUR_REPO/autonomous.git
cd autonomous

# 2. 安装依赖
npm install       # 或 pnpm install
npx hardhat install
```

```bash
# 3. 配置环境
cp .env.example .env
# 编辑 .env，填入：
# - X402_API_KEY / X402_FACILITATOR
# - BASE_RPC_URL
# - PRIVATE_KEY (read-only vault key)
# - OPENAI_API_KEY / ANTHROPIC_API_KEY

# 4. 启动本地节点
npx hardhat node

# 5. 部署合约 (测试网)
npx hardhat run scripts/deploy.ts --network base-sepolia

# 6. 启动 Agent
npm run agent:trader      # 合约交易员 Agent
npm run agent:creator     # 内容创作者 Agent
npm run agent:full        # 全部 Agent 同时运行

# 7. 启动 Dashboard
npm run dev
```

---

## 📋 核心合约清单

```
smart-contracts/PredictionMarket.sol        # 预测市场主合约
smart-contracts/Vault.sol                   # 资金库 + 多签控制
smart-contracts/x402Processor.sol           # x402 支付处理器
smart-contracts/veilDPool.sol               # 隐私质押池 (基于 Veil 思路)
```

---

## 🔐 安全原则

- 🔒 **私钥不入代码**：所有密钥通过环境变量注入
- 🔒 **双签决策**：Vault 大额转账需 2/3 Agent 共识
- 🔒 **链上可审计**：每一步操作写入链上日志
- 🔷 **隐私优先**：x402 + 零知识证明 = 链上活动不可追踪

---

## 📖 文档

- [设计文档](./docs/DESIGN.md) — 完整系统架构
- [合约详情](./docs/CONTRACTS.md) — 智能合约设计
- [Agent 策略](./docs/AGENTS.md) — AI Agent 行为规则
- [x402 集成](./docs/X402.md) — x402 协议使用指南
- [预测市场机制](./docs/PREDICTION.md) — 市场设计与博弈论

---

## ⚡ 路线图

- [x] **Phase 1** — 仓库骨架 + 合约结构
- [ ] **Phase 2** — x402 集成 + Vault + Base 部署
- [ ] **Phase 3** — Trader Agent MVP 上线测试网
- [ ] **Phase 4** — Creator Agent 接入
- [ ] **Phase 5** — 预测市场上线
- [ ] **Phase 6** — DAO 治理 + 多链扩展

---

## 📜 License

MIT — 开源，无人管理，代码即法律。
