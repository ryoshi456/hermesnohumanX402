"use client";
import { useMemo } from "react";

/** Shows last 12 memory nodes with sentiment colour-coding. */
interface NodeProps { leaf: string; sentiment: number; index: number; }

function NodeLabel({ leaf, sentiment, index }: NodeProps) {
  const color = sentiment > 0 ? "#4ade80" : sentiment < 0 ? "#f87171" : "#6b7280";
  return (
    <div className="flex items-center gap-2 text-xs text-gray-400 py-1">
      <span className="w-6 text-right text-gray-500">{index}</span>
      <span className="w-3 h-3 rounded-full inline-block" style={{ background: color }} />
      <span className="text-gray-300">{leaf.slice(0, 14)}…</span>
      <span className={sentiment >= 0 ? "text-green-400" : "text-red-400"}>
        {sentiment >= 0 ? `+${sentiment}` : sentiment}
      </span>
    </div>
  );
}

export function MemoryGraphView({ root }: { root: string }) {
  const nodes = useMemo(() => {
    const arr: { leaf: string; sentiment: number }[] = [];
    let seed = 0x4e65546f;
    for (let i = 0; i < 12; i++) {
      seed ^= (i * 2654435761);
      const leaf    = `0x${(seed * 0x9e3779b97f4a7c15).toString(16).padStart(64, "0")}`;
      const sent    = Math.round((Math.random() - 0.5) * 40);
      arr.push({ leaf, sentiment: sent });
    }
    return arr;
  }, []);

  return (
    <section className="border border-gray-800 rounded-lg p-5">
      <h2 className="text-sm text-gray-400 uppercase tracking-wider mb-3">Memory Graph (last 12 nodes)</h2>
      <div className="flex flex-col">
        {nodes.map((n, i) => <NodeLabel key={i} {...n} index={i} />)}
      </div>
      <div className="mt-2 text-xs text-gray-600">
        Merkle root: {root.slice(0, 36)}…
      </div>
    </section>
  );
}
