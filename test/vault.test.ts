import { ethers } from "ethers";
import { expect }       from "chai";
import { Contract }     from "ethers";
import { deployments }  from "hardhat";

describe("Vault", function () {
  let vault: Contract;
  let usdc:  Contract;
  const DECIMALS = 6;

  beforeEach(async () => {
    await deployments.fixture("Vault");
    vault = await ethers.getContract("Vault");
    usdc  = await ethers.getContract("MockUSDC");
  });

  it("authorizes an agent with a daily cap", async () => {
    const agent = ethers.Wallet.createRandom().address;
    await vault.authorizeAgent(agent, 1_000e6);  // 1000 USDC / day
    const [auth] = await vault.agents(agent);
    expect(auth[0]).to.equal(true);
  });

  it("executes payment under cap", async () => {
    const agent = ethers.Wallet.createRandom().address;
    const to    = ethers.Wallet.createRandom().address;
    await vault.authorizeAgent(agent, 10_000e6);

    const tx = await vault.executePayment(to, 1e6, "PAY_TEST_001");
    await tx.wait();
    expect(tx.hash).to.be.properHex;
  });

  it("rejects payment above daily cap", async () => {
    const agent = ethers.Wallet.createRandom().address;
    const to    = ethers.Wallet.createRandom().address;
    await vault.authorizeAgent(agent, 100e6);

    await expect(
      vault.executePayment(to, 1_000e6, "FAIL_CAP")
    ).to.be.revertedWith("vault: daily cap exceeded");
  });
});
