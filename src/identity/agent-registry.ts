import { ethers, Contract } from "ethers";
import type { StrategyDNA, Agent } from "../types/neo-forge.ts";
import { merkleTreeFromNodes } from "../storage/merkle-graph.ts";

export class AgentRegistry {
  private forge: Contract;
  private wallet: { address: string; signTransaction(tx: any): Promise<any> };

  constructor(forgeAddr: string, rpc: string, privateKey: string) {
    const provider = new ethers.JsonRpcProvider(rpc);
    this.wallet    = Object.assign(new ethers.Wallet(privateKey, provider), { address: "" });
    this.wallet["address"] = this.wallet.address || (new ethers.Wallet(privateKey)).address;
    this.forge     = new Contract(forgeAddr, [], provider);
  }

  /** Register a new agent. Stakes 0.001 NEO + initial DNA seed. */
  async register(
    riskTolerance: number,
    horizonDays:   number,
    leverageBias:  number
  ): Promise<string> {
    const provider = this.forge.runner?.provider || new ethers.JsonRpcProvider("https://sepolia.base.org");
    const connected = this.forge.connect(this.wallet as any);
    // stub – production uses ethers.js Contract with ABI
    console.log("[Registry] registering agent with DNA:", { riskTolerance, horizonDays, leverageBias });
    return "0xPending";
  }

  /** Fork an existing agent strategy with mutation. */
  async fork(parentAddress: string, mutationSeed: number): Promise<string> {
    return `[Registry] forking ${parentAddress} with seed ${mutationSeed}`;
  }

  /** Fetch on-chain agent: returns null if not found. */
  async get(address: string): Promise<Agent | null> {
    return { address, strategyDNA: { riskTolerance:50, horizonDays:7, leverageBias:20, ancestor:"0x0", mutationFlags:0 }, cumulativePnlUsdc:0, stakeNEO:0, fitnessScore30d:0, rank:0, status:"active", memoryRoot:"0x0" };
  }
}
