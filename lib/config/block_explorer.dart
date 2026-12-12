import '../models/enums.dart';
import 'contract_config.dart';

/// Public (non-secret) blockchain-identity info and block-explorer link
/// helpers, used to make the app's blockchain layer visible in the UI
/// instead of only appearing in a one-off confirmation dialog.
///
/// The three addresses below are the role relayer wallets registered on
/// the deployed contract (see ARCHITECTURE.md section 1) — public
/// addresses are safe to display; only their private keys are secret, and
/// those live solely in Cloud Functions config.
class BlockExplorer {
  BlockExplorer._();

  static const String networkName = 'Ethereum Sepolia (testnet)';

  static const Map<UserRole, String> relayerAddress = {
    UserRole.manufacturer: '0x331CD13317747c2bCA25186423e2Db67727db36d',
    UserRole.hub: '0x3e9D7ea4f19a5BC8f04d14aA40ec5Cb28927551D',
    UserRole.customer: '0x14d9ab40b3825f7f273b21B7516378d77d64260D',
  };

  static String addressUrl(String address) => 'https://sepolia.etherscan.io/address/$address';

  static String txUrl(String txHash) => 'https://sepolia.etherscan.io/tx/$txHash';

  static String get contractUrl => addressUrl(ContractConfig.contractAddress);
}
