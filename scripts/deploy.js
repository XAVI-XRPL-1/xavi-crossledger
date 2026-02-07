const hre = require("hardhat");

async function main() {
  console.log("Deploying CrossLedgerRegistry to XRPL EVM Sidechain...\n");

  const [deployer] = await hre.ethers.getSigners();
  console.log("Deployer:", deployer.address);
  
  const balance = await hre.ethers.provider.getBalance(deployer.address);
  console.log("Balance:", hre.ethers.formatEther(balance), "XRP\n");

  // Deploy with deployer as initial relayer
  const CrossLedgerRegistry = await hre.ethers.getContractFactory("CrossLedgerRegistry");
  const registry = await CrossLedgerRegistry.deploy(deployer.address);
  await registry.waitForDeployment();

  const address = await registry.getAddress();
  console.log("✅ CrossLedgerRegistry deployed to:", address);
  console.log("   Explorer:", `https://explorer.xrplevm.org/address/${address}`);
  
  console.log("\nContract Settings:");
  console.log("- Relayer:", await registry.relayer());
  console.log("- Request Fee:", hre.ethers.formatEther(await registry.requestFee()), "XRP");
  
  const newBalance = await hre.ethers.provider.getBalance(deployer.address);
  console.log("\nGas Used:", hre.ethers.formatEther(balance - newBalance), "XRP");
  console.log("New Balance:", hre.ethers.formatEther(newBalance), "XRP");
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error(error);
    process.exit(1);
  });
