// Hardhat Deploy fixtures (for test / staging)
import { deployments } from "hardhat";

module.exports = async function ({ getNamedAccounts, deployments }: any) {
  const { deploy, get } = deployments;
  const { deployer }      = await getNamedAccounts();

  // ── Mock USDC ─────────────────────────────────────────────────
  const MockUSDC = await deploy("MockUSDC", {
    contract:  "MockERC20",
    from:      deployer,
    args:      ["USD Coin", "USDC", 6],
    log:       true,
  });

  // ── Vault ─────────────────────────────────────────────────────
  const Vault = await deploy("Vault", {
    from:      deployer,
    args:      [MockUSDC.address, [deployer], 1],
    log:       true,
  });

  // ── x402 Processor ────────────────────────────────────────────
  const X402 = await deploy("x402PaymentProcessor", {
    from:      deployer,
    args:      [MockUSDC.address, Vault.address],
    log:       true,
  });

  // ── Prediction Market ─────────────────────────────────────────
  const PM = await deploy("PredictionMarket", {
    from:      deployer,
    args:      [MockUSDC.address, Vault.address],
    log:       true,
  });

  // ── Privacy Staking Pool ───────────────────────────────────────
  await deploy("PrivacyStakingPool", {
    from:      deployer,
    args:      [MockUSDC.address],
    log:       true,
  });
};
