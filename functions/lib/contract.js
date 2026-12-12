const { ethers } = require('ethers');
const { HttpsError } = require('firebase-functions/v2/https');
const abi = require('./BlockVerify.abi.json');

/// The three role relayer wallets — the entire justification for this
/// Cloud Functions layer existing at all (ARCHITECTURE.md section 1). Each
/// caller is re-checked against their Firestore role before a transaction
/// is ever signed with one of these.
function loadRelayerWallets(provider) {
  return {
    manufacturer: new ethers.Wallet(requireEnv('MANUFACTURER_PRIVATE_KEY'), provider),
    hub: new ethers.Wallet(requireEnv('HUB_PRIVATE_KEY'), provider),
    customer: new ethers.Wallet(requireEnv('CUSTOMER_PRIVATE_KEY'), provider),
  };
}

function requireEnv(name) {
  const value = process.env[name];
  if (!value) {
    throw new Error(`Missing required environment variable: ${name}`);
  }
  return value;
}

let _provider;
let _wallets;
let _contract;

function getProvider() {
  return (_provider ??= new ethers.JsonRpcProvider(requireEnv('SEPOLIA_RPC_URL')));
}

function getWallets() {
  return (_wallets ??= loadRelayerWallets(getProvider()));
}

/// A read/write contract instance connected to a specific role's wallet.
function contractAs(role) {
  const wallet = getWallets()[role];
  if (!wallet) throw new Error(`Unknown role: ${role}`);
  _contract ??= new ethers.Contract(requireEnv('CONTRACT_ADDRESS'), abi, getProvider());
  return _contract.connect(wallet);
}

function roleWalletAddress(role) {
  const wallet = getWallets()[role];
  if (!wallet) throw new Error(`Unknown role: ${role}`);
  return wallet.address;
}

/// keccak256(utf8Bytes(id)) — the same on-chain id derivation used
/// everywhere a shipmentId/issueId string needs to become a bytes32 key.
function onChainId(idString) {
  return ethers.keccak256(ethers.toUtf8Bytes(idString));
}

const ZERO_HASH = '0x' + '00'.repeat(32);

/// A SHA-256 hex string as stored in Firestore (64 lowercase hex chars, no
/// 0x prefix — see StorageService in the Flutter app) into a bytes32
/// calldata value.
function evidenceHashToBytes32(sha256Hex) {
  if (!sha256Hex) return ZERO_HASH;
  return sha256Hex.startsWith('0x') ? sha256Hex : `0x${sha256Hex}`;
}

/// Every write to the contract follows the same two-step shape: submit the
/// transaction, then wait for it to be mined. Without this wrapper, a
/// failure at either step (most commonly the relayer wallet for that role
/// running low on Sepolia test ETH, or the contract rejecting the call
/// during gas estimation) was an uncaught exception that Firebase's onCall
/// handler silently downgrades to a generic "internal" error with no
/// explanation — the client would just see "Blockchain action failed.
/// Please try again," and retrying would never help since the underlying
/// cause (an empty wallet, a stale state) doesn't go away on its own.
///
/// Call as: `const receipt = await submitTransaction(contractAs(role).method(...args));`
async function submitTransaction(txPromise) {
  let tx;
  try {
    tx = await txPromise;
  } catch (err) {
    throw translateTxError(err);
  }

  let receipt;
  try {
    receipt = await tx.wait();
  } catch (err) {
    throw translateTxError(err);
  }

  if (receipt.status === 0) {
    throw new HttpsError('aborted', 'The blockchain transaction reverted. No changes were recorded — please try again.');
  }
  return receipt;
}

function translateTxError(err) {
  const code = err && err.code;

  if (code === 'INSUFFICIENT_FUNDS') {
    return new HttpsError(
      'resource-exhausted',
      "This role's relayer wallet has run out of Sepolia test ETH and can't submit the transaction right now. " +
        'This is a testnet funding issue, not a problem with your action — please contact the project maintainer.',
    );
  }
  if (code === 'CALL_EXCEPTION' || code === 'UNPREDICTABLE_GAS_LIMIT') {
    return new HttpsError(
      'failed-precondition',
      'The smart contract rejected this action — the shipment may have already moved past this stage, ' +
        'possibly from another action completing first.',
    );
  }
  if (code === 'NETWORK_ERROR' || code === 'TIMEOUT' || code === 'SERVER_ERROR') {
    return new HttpsError('unavailable', 'Could not reach the Sepolia network in time. Please try again in a moment.');
  }
  return new HttpsError('internal', 'The blockchain transaction failed unexpectedly. Please try again.');
}

module.exports = {
  contractAs,
  roleWalletAddress,
  onChainId,
  evidenceHashToBytes32,
  ZERO_HASH,
  submitTransaction,
};
