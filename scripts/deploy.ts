import { ethers } from "hardhat";

async function main() {
	const [deployer] = await ethers.getSigners();
	console.log("Deployer:", deployer.address);

	const GameTower = await ethers.getContractFactory("GameTower");
	// const contract = await GameTower.deploy(deployer.address);
	const contract = await GameTower.deploy("0xa250eC207212546616537dAA4a5e0E414d0D53dC");
	await contract.waitForDeployment();

	console.log("GameTower deployed:", await contract.getAddress());
}

main().catch((e) => {
	console.error(e);
	process.exit(1);
}); 