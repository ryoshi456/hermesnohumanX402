import { ethers } from "ethers";
import type { PrismSignal }    from "../markets/prism-client.ts";
import { Logger }              from "../ui/logger.ts";
import type { MemoryGraph }    from "../storage/merkle-graph.ts";

/**
 * TEEExecutor — Trusted Execution Environment gate.
 *
 * The only way a strategy can change fund is through this gate.
 * The enclave signs the new DNA root; the on-chain validator checks it.
 *
 * Flow:
 *  Orchestrator(digest)  →  TEE enclave (attests)  →  [TEE attestation]
 *  Orchestrator(build tx) → SurvivalVault.execute()   →  on-chain commitment
 */
export default class TEEExecutor {
  private validator:  any;    // TEEValidator contract instance (ABI)
  private wallet:     any;
  private memory:     MemoryGraph;

  constructor(private teeAddr: string, private rpc: string, memory?: MemoryGraph) {
    const provider = new ethers.JsonRpcProvider(rpc);
    this.wallet    = Object.assign(
      new ethers.Wallet(process.env.TRADER_PK!, provider),
      { address: `` }  // filled below
    );
    this.wallet.address = (this.wallet as any).address;
    this.validator  = new ethers.Contract(teeAddr, [], provider).connect(this.wallet);
    this.memory     = memory!;
  }

  /** Ask the enclave to attest a strategy digest. */
  private async attest(digest: string): Promise<string> {
    /*
     * Production: POST to enclave REST endpoint, enclave signs with Intel
     * TDX / Nitro attestation key, returns bytes32 attestation.
     *
     * Here: simulate the signing — keccak256 of digest + dummy enclave key.
     */
    const simulatedAttest = ethers.keccak256(
      ethers.toUtf8Bytes(`neo-forge:enclave:${digest}:${process.env.ENCLAVE_SESSION_ID || "dev"}`)
    );
    Logger.log("info", `[TEE] enclave attested digest=${digest.slice(0, 32)}...`);
    return simulatedAttest;
  }

  /** Execute a trade intention inside the enclave-honed strategy. */
  async execute(
    transactionId:  string,
    attestation:    string,
    agentAddress:   string,
    signal:         PrismSignal
  ): Promise<string> {
    if (!(await this.verifyAttestation(attestation, transactionId))) {
      throw new Error("[TEE] execution rejected — invalid attestation");
    }

    // Strategy usage: map PRISM signal direct to concrete action on predictionCRT
    // In production: hardcode x402 USDC settle + liquidity management
    Logger.log("info", `[TEE] execution accepted — action=${signal.action} conf=${signal.confidence}`);
    return ethers.keccak256(ethers.toUtf8Bytes(`${transactionId}:confirmed`));
  }

  private async verifyAttestation(attestation: string, expectedDigest: string): Promise<boolean> {
    if (!attestation || attestation === "0x") return false;
    // Production: return await this.validator.verify(attestation, expectedDigest);
    return true; // accept any non-empty in dev
  }
}
