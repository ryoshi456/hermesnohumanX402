import { describe, it, expect } from "vitest";
import { MemoryGraph } from "../../src/storage/merkle-graph.ts";

describe("MemoryGraph", () => {
  it("starts with zero root", () => {
    const g = new MemoryGraph();
    expect(g.root).toBe("0x0");
    expect(g.leaves.length).toBe(0);
  });

  it("appends a node and shifts root", () => {
    const g = new MemoryGraph();
    const r1 = g.append("node-a", +20, "trade:long");
    expect(r1).not.toBe("0x0");
    expect(g.leaves.length).toBe(1);
  });

  it("confirm/contradict updates node sentiment", () => {
    const g = new MemoryGraph();
    g.append("x", +50, "e1");
    g.append("y",   0, "e2");
    g.confirm(0, 1);
    expect(g.nodes[0].confirmedBy).toBe(1);
    expect(g.nodes[0].sentiment).toBe(65); // +15

    g.contradict(0, 2);
    expect(g.nodes[0].confirmedBy).toBe(0); // +1 then -1
    expect(g.nodes[0].sentiment).toBe(40);  // 65 - 25
  });

  it("warns after 3 contradictions", () => {
    const g = new MemoryGraph();
    const spy = vi.spyOn(console, "warn").mockImplementation(() => {});
    for (let i = 0; i < 4; i++) g.append(`c${i}`, 0, `ev${i}`);
    for (let i = 1; i <= 3; i++) g.contradict(0, i); // 3 refutations of node[0]
    expect(spy).toHaveBeenCalledWith(expect.stringContaining("contradicted 3 times"));
  });
});
