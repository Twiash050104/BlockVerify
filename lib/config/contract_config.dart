/// Public, non-secret blockchain config for the read-only client.
///
/// The RPC URL and deployed address are safe to embed (they're public
/// information, unlike the relayer private keys, which live only in Cloud
/// Functions config — see ARCHITECTURE.md section 1). Both are placeholders
/// until Phase 9's `npm run deploy:sepolia` produces a real address.
class ContractConfig {
  ContractConfig._();

  /// A public Sepolia RPC endpoint is fine for read-only calls (no API key
  /// needed for light, infrequent view-function usage). Swap for your own
  /// Infura/Alchemy URL if rate limits become an issue during the demo.
  static const String sepoliaRpcUrl = 'https://ethereum-sepolia-rpc.publicnode.com';

  static const int sepoliaChainId = 11155111;

  /// Deployed 2026-09-21 to Sepolia via contracts/scripts/deploy.js.
  static const String contractAddress = '0xE79B54ceEf1EcAb4Ae2C859C915656EA58EF368a';

  static const String abiAssetPath = 'assets/contracts/BlockVerify.abi.json';
}
