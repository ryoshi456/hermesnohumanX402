import { ethers } from "ethers";
import { expect }      from "chai";
import { deployments } from "hardhat";

describe("x402Processor", function () {
  let proc:  any;
  let vault: any;
  let usdc:  any;

  beforeEach(async () => {
    await deployments.fixture("x402");
    proc  = await ethers.getContract("x402PaymentProcessor");
    vault = await ethers.getContract("Vault");
    usdc  = await ethers.getContract("MockUSDC");
  });

  it("settles a valid payment payload", async () => {
    const payer  = ethers.Wallet.createRandom();
    const payee  = ethers.Wallet.createRandom().address;
    const amount = 1e6; // 1 USDC

    const messageHash = ethers.solidityPacked(
      ["address", "address", "uint256", "uint256", "uint256"],
      [payer.address, payee, amount, 1, Math.floor(Date.now()/1000)]
    );
    const hash = ethers.hashMessage(messageHash);
    const sig  = await payer.signMessage(ethers.getBytes(hash));

    await expect(
      proc.settlePayment({
        payer, payee, amount,
        resourceId:  1n,
        timestamp:   BigInt(Math.floor(Date.now()/1000)),
        signature:   ethers.splitSignature(sig).compactSignature,
      })
    ).to.emit(proc, "PaymentSettled");
  });

  it("rejects duplicate payload", async () => {
    const payer  = ethers.Wallet.createRandom();
    const payee  = ethers.Wallet.createRandom().address;
    const sig    = async (): Promise<string> => {
      const messageHash = ethers.hashMessage(
        ethers.solidityPacked(
          ["address","address","uint256","uint256","uint256"],
          [payer.address, payee, 1e6, 1n, BigInt(Math.floor(Date.now()/1000))]
        )
      );
      const signed = await payer.signMessage(ethers.getBytes(messageHash));
      return ethers.splitSignature(signed).compactSignature;
    };

    const s = await sig();
    const payload = {
      payer, payee, amount: 1e6,
      resourceId:  1n,
      timestamp:   BigInt(Math.floor(Date.now()/1000)),
      signature:   s,
    };
    await proc.settlePayment(payload);
    await expect(proc.settlePayment(payload)).to.be.revertedWith("x402: duplicate");
  });
});
