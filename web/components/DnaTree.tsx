"use client";
import { useEffect, useState } from "react";

/** Visualizes the full strategy-DNA lineage tree for the current agent. */
export function DnaTree() {
  const [ancestors, setAncestors] = useState<string[]>([]);
  useEffect(() => {
    // stub — fetch from contract in production
    const mock = Array.from({ length: 5 }, (_, i) =>
      `0x${"ab".repeat(32 - i.toString().length)}${i}`
    );
    setAncestors(mock);
  }, []);

  if (ancestors.length === 0) return <div className="mt-6 text-gray-500">loading DNA tree…</div>;

  return (
    <section className="border border-gray-800 rounded-lg p-5 mb-6">
      <h2 className="text-sm text-gray-400 uppercase tracking-wider mb-4">Strategy DNA Lineage</h2>
      <div className="flex items-center gap-3 overflow-x-auto pb-2">
        {ancestors.map((h, i) => (
          <div key={h} className="flex items-center gap-2">
            <div className="bg-gray-800 border border-gray-600 rounded px-3 py-1.5 text-xs text-gray-300 whitespace-nowrap">
              gen {i}: {h.slice(0, 18)}…
            </div>
            {i < ancestors.length - 1 && (
              <span className="text-gray-500 text-lg">→</span>
            )}
          </div>
        ))}
      </div>
    </section>
  );
}
