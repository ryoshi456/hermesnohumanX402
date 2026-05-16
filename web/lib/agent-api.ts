const BASE = process.env.NEXT_PUBLIC_API_BASE || "http://localhost:4000";
export async function memoryRoot(): Promise<{ root: string }> {
  const r = await fetch(`${BASE}/memory-root`);
  return r.json();
}
export async function pnl30d(): Promise<{ pnlUsdc: number }> {
  const r = await fetch(`${BASE}/pnl-30d`);
  return r.json();
}
