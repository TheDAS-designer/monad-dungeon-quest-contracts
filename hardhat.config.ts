import { HardhatUserConfig } from "hardhat/config";
import "@nomicfoundation/hardhat-toolbox";
import * as dotenv from "dotenv";

dotenv.config();

const PRIVATE_KEY = process.env.PRIVATE_KEY || "";
const MONAD_RPC_URL = process.env.MONAD_RPC_URL || "https://testnet-rpc.monad.xyz";

const config: HardhatUserConfig = {
	solidity: {
		version: "0.8.24",
		settings: {
			optimizer: { enabled: true, runs: 200 }
		}
	},
	networks: {
		monadTestnet: {
			chainId: 10143,
			url: MONAD_RPC_URL,
			accounts: PRIVATE_KEY ? [PRIVATE_KEY] : [],
			gasPrice: 50_000_000_000 // 50 gwei (Monad testnet 固定基准费)
		}
	}
};

export default config; 