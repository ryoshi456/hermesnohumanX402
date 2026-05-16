import { keccak256, concat } from "ethers";

/** A single node in the agent on-chain memory graph. */
export interface MemoryNode {
  leafHash:    string;  // keccak256(content)
  sentiment:   number;  // -100..+100
  sourceEvent: string;  // marketId · 'signal' · 'fork'
  confirmedBy: number;  // how many later nodes reference it
}

/** Append-only Merkle stream stored as an array of hashes. */
export class MemoryGraph {
  root:    string  = "0x0";
  leaves:  string[] = [];
  nodes:   MemoryNode[] = [];

  /// Append a new memory node and recompute the incremental root.
  append(contentHash: string, sentiment: number, sourceEvent: string): string {
    const leaf = keccak256(contentHash); // abstract content IPFS hash
    this.leaves.push(leaf);
    this.nodes.push({ leafHash: leaf, sentiment, sourceEvent, confirmedBy: 0 });

    // incremental Merkle: each step wraps (prev_root, leaf, count)
    this.root = keccak256(
      concat([ethers.toBeArray(this.root), ethers.toBeArray(leaf), ethers.toBeArray(this.leaves.length)])
    );
    return this.root;
  }

  /// Generate a sparse Merkle proof for a leaf at `index`.
  /// In production: call TEEExecutor.settleExecution after the agent signs the memory root.
  proof(index: number): string[] {
    // stub — use merkle-lib or merkletreejs in production
    return [];
  }

  /// Strengthen a node when a subsequent node confirms its prediction.
  confirm(authorIndex: number, confirmationIndex: number): void {
    this.nodes[authorIndex].confirmedBy++;
    this.nodes[authorIndex].sentiment = Math.min(
      +100, this.nodes[authorIndex].sentiment + 15   // positive reinforcement
    );
  }

  /// Weaken a node when a subsequent event contradicts it.
  /// If confirmedBy reaches -3 the node is flagged for DNA review.
  contradict(authorIndex: number, contradictionIndex: number): void {
    this.nodes[authorIndex].confirmedBy--;
    this.nodes[authorIndex].sentiment = Math.max(
      -100, this.nodes[authorIndex].sentiment - 25  // stronger punishment
    );
    if (this.nodes[authorIndex].confirmedBy <= -3) {
      console.warn(`[MemoryGraph] Node ${authorIndex} contradicted 3 times — DNA review recommended`);
    }
  }
}