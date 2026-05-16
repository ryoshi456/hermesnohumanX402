import { deployments } from "hardhat";

export async function deployAll(env: "test" | "sepolia" | "mainnet") {
  const { deploy } = deployments;
  const { deployer } = await deployments.getNamedAccounts();

  const USDC = process.env.USDC_ADDRESS!;

  const forge  = await deploy("NeoForgeCore",     { from: deployer, args: [],                    log: true });
  const tee    = await deploy("TEEValidator",     { from: deployer, args: [],                    log: true });
  const vault  = await deploy("SurvivalVault",    { from: deployer, args: [USDC, forge.address, tee.address], log: true });
  const nf     = await deploy("NeoForgeCore",     { from: deployer, args: [],                    log: true });
  const pm     = await deploy("PredictionCRT",    { from: deployer, args: [USDC, nf.address],    log: true });
  const mg     = await deploy("MarketGenesis",    { from: deployer, args: [USDC, nf.address],    log: true });

  console.log("\n=== Deployment Summary =================================");
  console.log("Network:", env);
  console.log("USDC:   ", USDC);
  console.log("Forge:  ", forge.address);
  console.log("Vault:  ", vault.address);
  console.log("TEE:    ", tee.address);
  console.log("PM CRT: ", pm.address);
  console.log("MktGen: ", mg.address);
  console.log("========================================================
");
}
