/** Test helpers and fixtures (extends hardhat-deploy) */
import { ethers } from "hardhat";
import { Contract, Signer, Wallet } from "ethers";
import { getNamedAccounts } from "hardhat";

/** Deploy a full stack of contracts for integration tests */
export async function deployTestFixture(): Promise<{
  deployer: Signer;
  usdc:     Contract;
  vault:    Contract;
  x402:     Contract;
  pm:       Contract;
  pool:     Contract;
}> {
  const { deployer } = await getNamedAccounts();
  const signer = await ethers.getSigner(deployer);

  const USDC = await ethers.getContractFactory("MockUSDC");
  const usdc = await USDC.deploy();
  await usdc.waitForDeployment();

  const Vault = await ethers.getContractFactory("Vault");
  const vault = await Vault.deploy(
    await usdc.getAddress(),
    [deployer, deployer, deployer],
    2
  );
  await vault.waitForDeployment();

  const X402 = await ethers.getContractFactory("x402PaymentProcessor");
  const x402 = await X402.deploy(await usdc.getAddress(), await vault.getAddress());

  const PM = await ethers.getContractFactory("PredictionMarket");
  const pm = await PM.deploy(await usdc.getAddress(), await vault.getAddress());

  const Pool = await ethers.getContractFactory("PrivacyStakingPool");
  const pool = await Pool.deploy(await usdc.getAddress());

  // Mint test USDC to deployer
  const amt = 1_000_000n * 10n ** 6n;
  await (usdc as any).mint(deployer, amt);

  return { deployer: signer, usdc, vault, x402, pm, pool };
}

/** Fund an address with test USDC */
export async function fund(usdc: Contract, to: string, amount: bigint) {
  const [deployer] = await ethers.getSigners();
  await usdc.connect(deployer).mint(to, amount);
}
