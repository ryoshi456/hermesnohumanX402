import { ethers } from "ethers";
import { expect }      from "chai";
import { deployments } from "hardhat";

describe("PredictionMarket", function () {
  let pm:   any;
  let vault: any;
  let usdc: any;

  beforeEach(async () => {
    await deployments.fixture("PredictionMarket");
    pm    = await ethers.getContract("PredictionMarket");
    vault = await ethers.getContract("Vault");
    usdc  = await ethers.getContract("MockUSDC");
  });

  it("creates a market", async () => {
    const endTime = Math.floor(Date.now() / 1000) + 86400;
    const marketId = await pm.createMarket("BTC > 100K?", endTime);
    const market   = await pm.getMarket(marketId);
    expect(market[0])..to.equal("BTC > 100K?");
  });

  it("adds liquidity and trades", async () => {
    const endTime = Math.floor(Date.now() / 1000) + 86400;
    const marketId = await pm.createMarket("BTC > 100K?", endTime);

    await pm.addLiquidity(marketId, 1_000_000); // 1 USDC
    const shares = await pm.quoteShares(marketId, true, 500_000);
    expect(shares).to.be.closeTo(500_000n, 500n); // ≈ 0.5 with slippage
  });

  it("rejects trading a resolved market", async () => {
    const endTime = Math.floor(Date.now() / 1000) + 3600;
    const marketId = await pm.createMarket("Expired", endTime - 4000);
    await expect(pm.buyShares(marketId, true, 1e6, 1))
      .to.be.revertedWith("pm: resolved");
  });
});
