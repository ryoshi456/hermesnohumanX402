"use client";
import { useEffect, useState } from "react";
import { MemoryGraphView }   from "../components/MemoryGraphView.tsx";
import { DnaTree }           from "../components/DnaTree.tsx";

export default function Dashboard() {
  const [root, setRoot]       = useState<string>("0x" + "0".repeat(64));
  const [pnl,  setPnl]        = useState<number>(0);
  const [score,setScore]      = useState<number>(0);

  useEffect(() => {
    const id = setInterval(() => {
      // Replace with real fetch to your local agent server
      setRoot(Math.random().toString(16).slice(2, 66).padStart(64, "0"));
      setPnl(Math.round(Math.random() * 10_000));
      setScore(Math.round(Math.random() * 100));
    }, 5000);
    return () => clearInterval(id);
  }, []);

  return (
    <main className="min-h-screen bg-gray-950 text-white p-8 font-mono">
      <header className="mb-10">
        <h1 className="text-3xl font-bold">neo-forge</h1>
        <p className="text-gray-400 text-sm mt-1">
          Autonomous Agent Economy — x402 · Memory · Genetics · Market Genesis
        </p>
      </header>

      <div className="grid grid-cols-3 gap-4 mb-6">
        <Card label="Memory Root" value={root.slice(0, 22) + "…"} />
        <Card label="PnL 30d"    value={`$${(pnl / 1e6).toFixed(3)}`} />
        <Card label="DNA Fitness" value={`${score}/100`} />
      </div>

      <DnaTree />
      <MemoryGraphView root={root} />
    </main>
  );
}

const Card = ({ label, value }: { label: string; value: React.ReactNode }) => (
  <div className="bg-gray-900 border border-gray-700 rounded-lg p-4">
    <div className="text-gray-400 text-xs uppercase">{label}</div>
    <div className="text-xl font-bold mt-1">{value}</div>
  </div>
);
