import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/block_explorer.dart';
import '../config/contract_config.dart';
import '../models/enums.dart';
import '../services/blockchain_service.dart';
import '../theme/app_theme.dart';
import 'pulsing_dot.dart';

/// Proves the shipment's status isn't just a Firestore field by reading it
/// directly from the deployed smart contract (read-only, no signing key —
/// see BlockchainService.getShipment). This is the same on-chain state
/// anyone could independently verify via a block explorer or their own
/// Ethereum node — the app isn't the only source of truth for it.
class OnChainStatusCard extends StatefulWidget {
  const OnChainStatusCard({super.key, required this.onChainId});

  final String onChainId;

  @override
  State<OnChainStatusCard> createState() => _OnChainStatusCardState();
}

class _OnChainStatusCardState extends State<OnChainStatusCard> {
  final _blockchainService = BlockchainService();
  late Future<OnChainShipment> _future;

  @override
  void initState() {
    super.initState();
    _future = _blockchainService.getShipment(widget.onChainId);
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      color: const Color(0xFFF3F7FE),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.link, size: 18, color: AppColors.primaryBlue),
                const SizedBox(width: 8),
                const Text(
                  'On-Chain Record',
                  style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.primaryBlue),
                ),
                const Spacer(),
                InkWell(
                  onTap: () => launchUrl(Uri.parse(BlockExplorer.contractUrl), mode: LaunchMode.externalApplication),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'View Contract',
                        style: TextStyle(fontSize: 12, color: AppColors.primaryBlue, fontWeight: FontWeight.w600),
                      ),
                      Icon(Icons.open_in_new, size: 12, color: AppColors.primaryBlue),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            FutureBuilder<OnChainShipment>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        SizedBox(width: 8),
                        Text('Reading live status from Sepolia...', style: TextStyle(fontSize: 12, color: Colors.black54)),
                      ],
                    ),
                  );
                }
                if (snapshot.hasError || snapshot.data == null || !snapshot.data!.exists) {
                  return const Text(
                    'Could not reach the blockchain right now. This does not affect the app\'s normal operation — only this live read.',
                    style: TextStyle(fontSize: 12, color: Colors.black54),
                  );
                }
                final onChain = snapshot.data!;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const PulsingDot(color: AppColors.success),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Status on-chain: ${onChain.status.displayLabel}',
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Network: ${BlockExplorer.networkName}',
                      style: const TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                    Text(
                      'Contract: ${_shortAddress(ContractConfig.contractAddress)}',
                      style: const TextStyle(fontSize: 12, color: Colors.black54, fontFamily: 'monospace'),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  String _shortAddress(String address) {
    if (address.length <= 14) return address;
    return '${address.substring(0, 8)}…${address.substring(address.length - 6)}';
  }
}
