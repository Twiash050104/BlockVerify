import 'package:flutter/material.dart';

import '../../services/blockchain_service.dart';
import 'public_verification_screen.dart';

/// Product feature #5 — "Shipment Verification Record". Deliberately reuses
/// the exact same safe, public getPublicShipmentStatus data and rendering
/// as PublicVerificationScreen (see product feature #4) rather than
/// standing up a second summarization path — this record is presented as a
/// BlockVerify audit/verification record, not a legally recognized
/// certificate (shown explicitly in VerificationResultCard).
class VerificationRecordScreen extends StatefulWidget {
  const VerificationRecordScreen({super.key, required this.shipmentId});

  final String shipmentId;

  @override
  State<VerificationRecordScreen> createState() => _VerificationRecordScreenState();
}

class _VerificationRecordScreenState extends State<VerificationRecordScreen> {
  final _blockchainService = BlockchainService();
  late Future<PublicShipmentStatus> _future;

  @override
  void initState() {
    super.initState();
    _future = _blockchainService.getPublicShipmentStatus(widget.shipmentId);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Verification Record')),
      body: SafeArea(
        child: FutureBuilder<PublicShipmentStatus>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError || snapshot.data == null) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    snapshot.error is BlockchainException
                        ? (snapshot.error as BlockchainException).message
                        : 'Could not load the verification record.',
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'This record can be shared with anyone — it contains no private '
                  'account information, only the shipment\'s public verification status.',
                  style: TextStyle(fontSize: 12, color: Colors.black54),
                ),
                const SizedBox(height: 16),
                VerificationResultCard(result: snapshot.data!),
              ],
            );
          },
        ),
      ),
    );
  }
}
