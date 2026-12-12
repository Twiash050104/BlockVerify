require('@nomicfoundation/hardhat-toolbox');
require('dotenv').config();

const SEPOLIA_RPC_URL = process.env.SEPOLIA_RPC_URL || '';
const DEPLOYER_PRIVATE_KEY = process.env.DEPLOYER_PRIVATE_KEY || '';
const MANUFACTURER_PRIVATE_KEY = process.env.MANUFACTURER_PRIVATE_KEY || '';
const HUB_PRIVATE_KEY = process.env.HUB_PRIVATE_KEY || '';
const CUSTOMER_PRIVATE_KEY = process.env.CUSTOMER_PRIVATE_KEY || '';

// Only include real keys when present, so `hardhat compile`/local `hardhat
// test` work fine with no .env file at all (they use Hardhat's own
// built-in local network and throwaway accounts instead).
const sepoliaAccounts = [
  DEPLOYER_PRIVATE_KEY,
  MANUFACTURER_PRIVATE_KEY,
  HUB_PRIVATE_KEY,
  CUSTOMER_PRIVATE_KEY,
].filter((key) => key.length > 0);

/** @type import('hardhat/config').HardhatUserConfig */
module.exports = {
  solidity: {
    version: '0.8.24',
    settings: {
      optimizer: { enabled: true, runs: 200 },
    },
  },
  networks: {
    sepolia: {
      url: SEPOLIA_RPC_URL,
      accounts: sepoliaAccounts,
    },
  },
};
