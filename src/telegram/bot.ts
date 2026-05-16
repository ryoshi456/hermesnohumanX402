/** Telegram Bot entry-point for NeoForge.
 *
 * Commands:
 *   /start      — register your Telegram chat with the agent
 *   /status     — show live agent status (memory root, DNA hash, PnL)
 *   /dna        — show strategy DNA params
 *   /markets    — list active + spawned sub-markets
 *   /immolate   — (owner only) trigger self-immolation for testing
 *   /pause      — (owner only) pause orchestrator
 *   /resume     — (owner only) resume orchestrator
 *
 * All commands are routed to the orchestrator. The bot is intentionally
 * read-only except for owner commands — no wallet keys stored here.
 */
import { TelegramBot }    from "grammy";
import type { Bot, Context } from "grammy";
import { Orchestrator }   from "../orchestrator.ts";
import { Logger }         from "../logger.ts";

const token  = process.env.TELEGRAM_BOT_TOKEN!;
const chatId = process.env.TELEGRAM_CHAT_ID;   // optional: restrict to one chat

export let tgBot: Bot;

function buildCommands(bot: Bot): Bot {
  bot.start(async (ctx: Context) => {
    await ctx.reply(
      "🧠 *NeoForge Agent is online*\n\n"
      "Commands:\n"
      "  /status \u2014 agent health\n"
      "  /dna \u2014 strategy DNA\n"
      "  /markets \u2014 active markets\n"
      "  /attestations \u2014 recent TEE proofs",
      { parse_mode: "MarkdownV2" }
    );
  });

  bot.command("status", async (ctx: Context) => {
    const orch = Orchestrator.getInstance();
    const snap = orch.snapshot();
    await ctx.reply(
      `*NeoForge Status*\n\n`
      + `Memory root: \\`${snap.memoryRoot.slice(0, 22)}…\`\n`
      + `PnL 30d: \`$${(snap.pnl30dUsdc / 1e6).toFixed(3)}\`\n`
      + `DNA fitness: \`${snap.fitnessScore}/100\`\n`
      + `TEE attestations: \`${snap.attestationCount}\`\n`
      + `Uptime: \`${snap.uptime}s\``,
      { parse_mode: "MarkdownV2" }
    );
  });

  bot.command("dna", async (ctx: Context) => {
    const orch = Orchestrator.getInstance();
    const dna  = orch.currentDNA();
    await ctx.reply(
      `*Strategy DNA*\n\n`
      + `\`riskTolerance:   ${dna.riskTolerance}\`\n`
      + `\`horizonDays:     ${dna.horizonDays}\`\n`
      + `\`leverageBias:    ${dna.leverageBias}\`\n`
      + `\`ancestor:        ${dna.ancestor.slice(0, 18)}…\`\n`
      + `\`mutationFlags:   ${dna.mutationFlags}\``,
      { parse_mode: "MarkdownV2" }
    );
  });

  bot.command("markets", async (ctx: Context) => {
    const orch  = Orchestrator.getInstance();
    const markets = orch.activeMarkets();
    const lines = markets.map(m =>
      `• \`${m.question.slice(0, 40)}…\` — $${(m.liquidityUsdc/1e6).toFixed(0)}k`
    ).join("\n");
    await ctx.reply(`*Active Markets*\n\n${lines || "none"}`, { parse_mode: "MarkdownV2" });
  });

  bot.command("attestations", async (ctx: Context) => {
    const orch = Orchestrator.getInstance();
    const recent = orch.recentAttestations(5);
    const lines  = recent.map(a =>
      `• \`${a.digest.slice(0, 18)}…\` — ${a.action} @ ${new Date(a.ts).toISOString().slice(11, 19)}`
    ).join("\n");
    await ctx.reply(`*Recent TEE Attestations*\n\n${lines || "none"}`, { parse_mode: "MarkdownV2" });
  });

  // ─── Owner commands ──────────────────────────────────────────────────────────
  bot.command("immolate", async (ctx: Context) => {
    if (ctx.from?.id !== Number(process.env.OWNER_TG_ID)) {
      await ctx.reply("⛔ owner only"); return;
    }
    const orch = Orchestrator.getInstance();
    await orch.triggerSelfImmolation();
    await ctx.reply("🔥 self-immolation queued");
  });

  bot.command("pause", async (ctx: Context) => {
    if (ctx.from?.id !== Number(process.env.OWNER_TG_ID)) {
      await ctx.reply("⛔ owner only"); return;
    }
    Orchestrator.pause();
    await ctx.reply("⏸ orchestrator paused");
  });

  bot.command("resume", async (ctx: Context) => {
    if (ctx.from?.id !== Number(process.env.OWNER_TG_ID)) {
      await ctx.reply("⛔ owner only"); return;
    }
    Orchestrator.resume();
    await ctx.reply("▶️ orchestrator resumed");
  });

  return bot;
}

/** Main — start the Telegram bot long-poll loop. */
export async function startTGBot(orch: Orchestrator): Promise<void> {
  tgBot = buildCommands(new TelegramBot(token));
  Logger.info("[TG Bot] starting…");
  await tgBot.init();
  await tgBot.start();

  // optional: restrict to a single chat
  if (chatId) {
    (tgBot as any).api.configTG.secret_token = chatId;
  }

  Logger.info("[TG Bot] polling started");
}