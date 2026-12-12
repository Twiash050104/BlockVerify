const fs = require('fs');
const path = require('path');
const hre = require('hardhat');

async function main() {
  const [deployer] = await hre.ethers.getSigners();
  console.log('Deploying BlockVerify with account:', deployer.address);

  const BlockVerify = await hre.ethers.getContractFactory('BlockVerify');
  const contract = await BlockVerify.deploy();
  await contract.waitForDeployment();

  const address = await contract.getAddress();
  console.log('BlockVerify deployed to:', address);
  console.log('Network:', hre.network.name);

  const outPath = path.join(__dirname, '..', 'deployment.json');
  fs.writeFileSync(
    outPath,
    JSON.stringify({ network: hre.network.name, address, deployer: deployer.address }, null, 2),
  );
  console.log('Wrote', outPath);
  console.log('\nNext: npm run register-roles:sepolia');
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
