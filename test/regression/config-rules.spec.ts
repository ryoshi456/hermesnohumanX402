import { describe, it, expect } from "vitest";
import { readFileSync, existsSync } from "fs";
import { resolve } from "path";

const base = resolve("../../.."); // repo root

describe("Config Integrity Rules", () => {
  const yaml = readFileSync(resolve(base, "config/config.yaml"), "utf-8");

  it("must declare BASE_SEPOLIA_RPC_URL", () => {
    expect(yaml).toContain("BASE_SEPOLIA_RPC_URL");
  });

  it("must declare TRADER_PK (non-empty)", () => {
    expect(yaml).not.toContain("TRADER_PK=2
");
    expect(yaml).toMatch(/TRADER_PK=\$\{TRADER_PK\}|TRADER_PK=0x[0-9a-fA-F]/);
  });

  it("maxDailyUsdc must equal 100_000e6 equivalent", () => {
    expect(yaml).toMatch(/maxDailyUsdc:\s+100000/);
  });
});
