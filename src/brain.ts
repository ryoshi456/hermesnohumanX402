/** Orchestrator: runs all AI agents on a fixed schedule */
import { evaluateAgent, reviewContracts, fixCode } from "./agent-loop";
import { execSync } from "child_process";
import winston from "winston";
import dotenv from "dotenv";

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

const CYCLE_MS = 5 * 60_000;  // 5 minutes
const DEPLOY_MS = 86_400_000; // once per day

(async () => {
  logger.info("Autonomous Agent Economy - Orchestrator starting");

  // ── Warm-up deploy ───────────────────────────────────────────────
  if (process.argv.includes("--deploy")) {
    try {
      execSync("npx hardhat run scripts/deploy.ts --network base-sepolia", { stdio: "pipe" });
      logger.info("Contracts deployed to base-sepolia");
    } catch (e) {
      logger.error("Deployment failed:", e as any);
    }
  }

  // ── Trading loop ─────────────────────────────────────────────────
  const tradeTimer = setInterval(async () => {
    try {
      const result = await evaluateAgent();
      logger.info("Agent cycle result: " + result);
    } catch (err) {
      logger.error("Agent error:", err as any);
    }
  }, CYCLE_MS);

  // ── Self-review loop ─────────────────────────────────────────────
  const reviewTimer = setInterval(async () => {
    try {
      const status = await reviewContracts();
      logger.info("Review: " + status);
    } catch (err) {
      logger.error("Review error:", err as any);
    }
  }, CYCLE_MS * 2);

  // ── Daily auto-fix + commit ──────────────────────────────────────
  const fixTimer = setInterval(async () => {
    try {
      const changes = await fixCode();
      if (changes.length > 0) {
        logger.info("Auto-fix applied: " + JSON.stringify(changes));
        for (const f of changes) {
          execSync(`git add ${f}`, { stdio: "pipe" });
        }
        execSync('git commit -m "chore: auto-fix from orchestrator"', { stdio: "pipe" });
      }
    } catch (err) {
      logger.error("Auto-fix error:", err as any);
    }
  }, DEPLOY_MS);

  logger.info("Traders, reviewers, and fixers armed. Press Ctrl+C to stop.");

  // graceful shutdown
  process.on("SIGINT", () => {
    clearInterval(tradeTimer);
    clearInterval(reviewTimer);
    clearInterval(fixTimer);
    logger.info("Shutting down …");
    process.exit(0);
  });
})().catch(err => { logger.error("Fatal:", err); process.exit(1); });
