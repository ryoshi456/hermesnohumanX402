import { ethers, network } from "hardhat";
import { deployAll }    from "../hardhat-deploy/index.ts";

async function main() {
  const net = network.name as "test" | "sepolia" | "mainnet";
  console.log(`>>> Deploying NeoForge to ${net} ...`);
  await deployAll(net);
  console.log(">>> Done.");
}
main().catch((e) => { console.error(e); process.exit(1); });
