/** Absolute paths + pre-commit checks; total repo integrity check */
import { execSync } from "child_process";
import * as fs from "fs";
import * as path from "path";

export function checkIntegrity() {
  const requiredDirs = [
    "contracts", "src/agents", "src/orchestrator",
    "src/services", "src/utils", "test", "docs",
  ];
  for (const d of requiredDirs) {
    if (!fs.existsSync(d)) throw new Error(`MISSING_DIR: ${d}`);
  }
  // assert hardhat compiles
  execSync("npx hardhat compile", { stdio: "pipe" });
  // assert tests pass
  execSync("npx hardhat test --reporter dot", { stdio: "pipe" });
  console.log("integrity-ok");
}
