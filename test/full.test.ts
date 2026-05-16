import { expect } from "chai";
import { Contract, Signer, ethers } from "ethers";
import { MockERC20Factory } from "@openzeppelin/contracts";
import { deployments, ethers } from "hardhat";
import { getNamedAccounts, ethers } from "hardhat";

describe("Autonomous Agent Economy — Full Stack", function () {
  let deployer: Signer;
  let usdc:     Contract;
  let vault:    Contract;
  let pm:       Contract;
  let x402:     Contract;

  beforeEach(async () => {
    await deployments.fixture();
    const { deployer: d } = await getNamedAccounts();
    deployer = await ethers.getSigner(d);
    usdc  = await ethers.getContract("MockUSDC");
    vault = await ethers.getContract("Vault");
    pm    = await ethers.getContract("PredictionMarket");
    x402  = await ethers.getContract("x402PaymentProcessor");
  });

  describe("Vault", () => {
    it("tracks total USDC", async () => {
      expect(await vault.totalUSDC()).to.equal(0n);
    });
  });

  describe("PredictionMarket", () => {
    it("creates and queries a market", async () => {
      const ts = Math.floor(Date.now() / 1000) + 86400;
      const mid = await pm.createMarket("Test?", ts);
      const m   = await pm.getMarket(mid);
      expect((m as any)[0]).to.equal("Test?");
    });

    it("adds liquidity then quotes price", async () => {
      const ts         = Math.floor(Date.now() / 1000) + 86400;
      const mid        = await pm.createMarket("BTC?", ts);
      await pm.addLiquidity(mid, 1000 * 10 ** 6);
      const quote      = await pm.quoteShares(mid, true, 500 * 10 ** 6);
      expect(quote).to.be.closeTo(500_000n, 10_000n);
    });
  });

  describe("x402", () => {
    it("settles a valid payment", async () => {
      const payer  = ethers.Wallet.createRandom();
      const payee  = ethers.Wallet.createRandom().address;
      const amount = 1e6;

      const msgHash = ethers.solidityPackedKeccak256(
        ["address","address","uint256","uint256","uint256"],
        [payer.address, payee, amount, 1n, BigInt(Math.floor(Date.now()/1000))]
      );
      const ethHash = ethers.hashMessage(ethers.toUtf8Bytes(msgHash));
      const sig     = await payer.signMessage(ethers.toUtf8Bytes(ethHash));

      const { r, s, v } = ethers.splitSignature(sig);

      await expect(
        x402.settlePayment({
          payer: payer.address,
          payee,
          amount,
          resourceId:  1n,
          timestamp:   0n,
          signature:   ethers.AbiCoder.defaultAbiCoder().encode(
            ["bytes32", "bytes32", "uint8"],
            [r, s, v]
          ),
        })
      ).to.emit(x402, "PaymentSettled");
    });
  });
});
