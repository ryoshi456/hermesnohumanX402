import { HardhatUserConfig } from "hardhat/config";
import "@nomicfoundation/hardhat-toolbox";
import * as dotenv from "dotenv";
dotenv.config();

const config: HardhatUserConfig = {
  solidity: {
    version:  "0.8.24",
    settings: { optimizer: { enabled: true, runs: 200 }, viaIR: true },
  },
  networks: {
    hardhat: { chainId: 31337 },
    "base-sepolia": {
      url:      process.env.BASE_SEPOLIA_RPC_URL || "https://sepolia.base.org",
      accounts: process.env.TRADER_PK ? [process.env.TRADER_PK] : [],
      chainId:  84532,
    },
    base: {
      url:      process.env.BASE_MAINNET_RPC_URL || "https://mainnet.base.org",
      accounts: process.env.TRADER_PK ? [process.env.TRADER_PK] : [],
      chainId:  8453,
    },
  },
  sourcify: { enabled: true },
};
export default config;
