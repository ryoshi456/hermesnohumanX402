import { hardhat } from "hardhat";
import * as dotenv   from "dotenv";
import winston from "winston";
import { execSync } from "child_process";
import { evaluateAgent, reviewContracts, fixCode } from "./agent-loop";

function applyFix(patchedFiles: string[]): void {
  for (const f of patchedFiles) {
    execSync(`git add ${f}`, { stdio: "pipe" });
  }
  execSync('git commit -m "fix: self-apply from orchestrator"', { stdio: "pipe" });
}

dotenv.config();

const { combine, timestamp, printf, colorize } = winston.format;
const fmt = printf(({ level, message, timestamp }) =>
  `${timestamp} ${level}: ${message}`
);
export const logger = winston.createLogger({
  level: process.env.LOG_LEVEL ?? "info",
  format: combine(colorize(), timestamp(), fmt),
  transports: [new winston.transports.Console()],
});

const CYCLE_INTERVAL_MS = 5 * 60_000;  // every 5 min

(async () => {
  logger.info("Autonomous Agent Economy - Orchestrator starting");

  // ── Deploy (sepolia) ────────────────────────────────────────────
  const network = process.argv.includes("--deploy") ? "base-sepolia" : "hardhat";
  logger.info(`Network: ${network}`);

  await runCycle(network);

  if (process.argv.includes("--loop")) {
    setInterval(() => runCycle(network), CYCLE_INTERVAL_MS);
  } else {
    process.exit(0);
  }
})().catch(err => { logger.error("Fatal:", err); process.exit(1); });

/* ─────────────────────────────────────────────────────────────────── */
async function runCycle(network: string) {
  logger.info("-- Cycle start --");

  // 1. Evaluate agents (load + run once)
  try {
    const results = await evaluateAgent();
    logger.info(results);
  } catch (err) {
    logger.error("Agent execution error:", err as any);
  }

  // 2. Self-review: scan contracts for improvements
  try {
    await reviewContracts();
  } catch (err) {
    logger.error("Contract review error:", err as any);
  }

  // 3. Auto-code-fix if score < threshold
  try {
    const changes = await fixCode();
    if (changes.length > 0) {
      logger.info("Code fixed:", changes);
    }
  } catch (err) {
    logger.error("Self-fix error:", err as any);
  }

  logger.info("-- Cycle end --\n");
}
