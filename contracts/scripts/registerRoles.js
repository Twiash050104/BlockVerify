const fs = require('fs');
const path = require('path');
const hre = require('hardhat');

const Role = { NONE: 0, MANUFACTURER: 1, HUB: 2, CUSTOMER: 3 };

async function main() {
  const deploymentPath = path.join(__dirname, '..', 'deployment.json');
  if (!fs.existsSync(deploymentPath)) {
    throw new Error('deployment.json not found — run `npm run deploy:sepolia` first.');
  }
  const { address } = JSON.parse(fs.readFileSync(deploymentPath, 'utf8'));

  const [deployer, manufacturerWallet, hubWallet, customerWallet] = await hre.ethers.getSigners();
  const contract = await hre.ethers.getContractAt('BlockVerify', address, deployer);

  const registrations = [
    { wallet: manufacturerWallet, role: Role.MANUFACTURER, label: 'MANUFACTURER' },
    { wallet: hubWallet, role: Role.HUB, label: 'HUB' },
    { wallet: customerWallet, role: Role.CUSTOMER, label: 'CUSTOMER' },
  ];

  for (const { wallet, role, label } of registrations) {
    if (!wallet) {
      console.warn(`Skipping ${label}: no matching private key found in .env`);
      continue;
    }
    const tx = await contract.registerRoleAddress(wallet.address, role);
    await tx.wait();
    console.log(`Registered ${label} relayer wallet ${wallet.address}`);
  }

  console.log('\nDone. These are the addresses the Cloud Functions relayer (Phase 9) will sign with.');
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
