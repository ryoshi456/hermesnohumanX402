#!/usr/bin/env ts-node
import { ethers } from "hardhat";
import * as dotenv from "dotenv";
dotenv.config();

async function main() {
  const [deployer] = await ethers.getSigners();
  console.log(`🚀 Deploying Autonomous stack from ${deployer.address}`);

  // ── USDC on Base (verified) ──────────────────────────────────
  const USDC_ADDRESS = "0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913"; // Base USDC

  // ── 1️⃣ Vault ────────────────────────────────────────────────
  const Vault = await ethers.getContractFactory("Vault");
  const vault = await Vault.deploy(
    USDC_ADDRESS,
    [deployer.address],   // owners — replace with 3-of-5 multisig addresses
    1                      // threshold
  );
  await vault.waitForDeployment();
  console.log(`✅ Vault:            ${vault.target}`);

  // ── 2️⃣ x402 Payment Processor ───────────────────────────────
  const X402 = await ethers.getContractFactory("x402PaymentProcessor");
  const x402 = await X402.deploy(USDC_ADDRESS, vault.target);
  await x402.waitForDeployment();
  console.log(`✅ x402Processor:    ${x402.target}`);

  // ── 3️⃣ Prediction Market ─────────────────────────────────────
  const PM = await ethers.getContractFactory("PredictionMarket");
  const pm = await PM.deploy(USDC_ADDRESS, vault.target);
  await pm.waitForDeployment();
  console.log(`✅ PredictionMarket: ${pm.target}`);

  // ── 4️⃣ Privacy Staking Pool ──────────────────────────────────
  const Pool = await ethers.getContractFactory("PrivacyStakingPool");
  const pool = await Pool.deploy(USDC_ADDRESS);
  await pool.waitForDeployment();
  console.log(`✅ PrivacyStakingPool: ${pool.target}`);

  // ── Print Dep. Graph ─────────────────────────────────────────
  console.log("\n📡 Deployment Summary");
  console.log("────────────────────────────────────────────");
  console.log(`Network:         base-sepolia`);
  console.log(`Deployer:        ${deployer.address}`);
  console.log(`──`);
  console.log(`Vault:           ${vault.target}`);
  console.log(`x402Processor:   ${x402.target}`);
  console.log(`PredictionMarket:${pm.target}`);
  console.log(`PrivacyPool:     ${pool.target}`);
  console.log("────────────────────────────────────────────\n");
}

main()
  .then(() => process.exit(0))
  .catch((err) => { console.error(err); process.exit(1); });
