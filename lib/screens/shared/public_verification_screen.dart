import 'package:flutter/material.dart';

import '../../models/enums.dart';
import '../../services/blockchain_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/qr_fingerprint.dart';
import '../../widgets/pop_in.dart';
import 'scan_shipment_screen.dart';

/// Product feature "Public Shipment Verification": no BlockVerify account
/// required. Reachable straight from the login screen or by scanning a
/// shipment's QR code, this shows only safe, non-sensitive information —
/// see getPublicShipmentStatus (functions/index.js) for exactly what is
/// and isn't exposed.
class PublicVerificationScreen extends StatefulWidget {
  const PublicVerificationScreen({super.key, this.initialShipmentId});

  final String? initialShipmentId;

  @override
  State<PublicVerificationScreen> createState() => _PublicVerificationScreenState();
}

class _PublicVerificationScreenState extends State<PublicVerificationScreen> {
  final _blockchainService = BlockchainService();
  final _controller = TextEditingController();

  bool _isLoading = false;
  String? _error;
  PublicShipmentStatus? _result;

  /// Non-null only when the current result came from scanning a
  /// fingerprinted QR code — used to show the mismatch check below the
  /// result card. Cleared whenever the ID is checked by any other means.
  QrPayload? _scannedPayload;

  @override
  void initState() {
    super.initState();
    if (widget.initialShipmentId != null) {
      _controller.text = widget.initialShipmentId!;
      WidgetsBinding.instance.addPostFrameCallback((_) => _check());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _check({QrPayload? scannedPayload}) async {
    final id = _controller.text.trim();
    if (id.isEmpty) return;

    setState(() {
      _isLoading = true;
      _error = null;
      _result = null;
      _scannedPayload = scannedPayload;
    });
    try {
      final result = await _blockchainService.getPublicShipmentStatus(id);
      if (mounted) setState(() => _result = result);
    } on BlockchainException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _scan() async {
    final scanned = await Navigator.of(context).push<(String, QrPayload?)>(
      MaterialPageRoute(
        builder: (_) => ScanShipmentScreen(
          onScanned: (ctx, scannedId, payload) => Navigator.of(ctx).pop((scannedId, payload)),
        ),
      ),
    );
    if (scanned == null || !mounted) return;
    _controller.text = scanned.$1;
    _check(scannedPayload: scanned.$2);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Verify a Shipment')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Enter a BlockVerify shipment ID, or scan its QR code, to see its public verification status — no account needed.',
              style: TextStyle(color: Colors.black54),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'Shipment ID',
                      hintText: 'BV-2026-000123',
                    ),
                    onSubmitted: (_) => _check(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.qr_code_scanner),
                  tooltip: 'Scan QR',
                  onPressed: _scan,
                ),
              ],
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: _isLoading ? null : _check,
              child: _isLoading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Check Verification'),
            ),
            const SizedBox(height: 24),
            if (_error != null)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, color: AppColors.error),
                    const SizedBox(width: 10),
                    Expanded(child: Text(_error!)),
                  ],
                ),
              ),
            if (_result != null) ...[
              if (_scannedPayload != null) ...[
                _QrFreshnessBanner(scanned: _scannedPayload!, result: _result!),
                const SizedBox(height: 12),
              ],
              VerificationResultCard(result: _result!),
            ],
          ],
        ),
      ),
    );
  }
}

/// Shown when this result came from scanning a fingerprinted QR code.
/// Recomputes the expected fingerprint from the public result's current
/// status and latest confirmed transaction, and compares it against what
/// was embedded in the scanned code (see QrFingerprint) — a real,
/// deterministic check available even without an account.
class _QrFreshnessBanner extends StatelessWidget {
  const _QrFreshnessBanner({required this.scanned, required this.result});

  final QrPayload scanned;
  final PublicShipmentStatus result;

  @override
  Widget build(BuildContext context) {
    final expectedFingerprint = QrFingerprint.recompute(
      shipmentId: result.shipmentId,
      status: result.finalStatus,
      latestConfirmedTxHash: result.latestConfirmedTxHash,
    );
    final matches = scanned.fingerprint == expectedFingerprint;
    final color = matches ? AppColors.success : AppColors.warning;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PopIn(child: Icon(matches ? Icons.verified : Icons.warning_amber_rounded, color: color, size: 20)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  matches ? 'QR matches current on-chain record' : 'QR does not match current on-chain record',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: color),
                ),
                const SizedBox(height: 2),
                Text(
                  matches
                      ? 'This label was printed at the shipment\'s current checkpoint (${result.finalStatus.displayLabel}) and its fingerprint still matches.'
                      : 'This label was printed when the shipment was "${scanned.status.displayLabel}" — it is now "${result.finalStatus.displayLabel}". If that progression is expected, this is just an old label. If not, treat it as a possible tampered or reused label.',
                  style: const TextStyle(fontSize: 12, color: Colors.black87),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class VerificationResultCard extends StatelessWidget {
  const VerificationResultCard({super.key, required this.result});

  final PublicShipmentStatus result;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.verified_outlined, color: AppColors.primaryBlue),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'BlockVerify Verification',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(result.shipmentId, style: const TextStyle(fontFamily: 'monospace', color: Colors.black54)),
            if (result.productName != null) ...[
              const SizedBox(height: 2),
              Text(result.productName!, style: const TextStyle(fontSize: 13, color: Colors.black54)),
            ],
            const Divider(height: 28),
            _CheckRow(label: 'Manufacturer', verified: result.manufacturerVerified),
            _CheckRow(label: 'Hub', verified: result.hubVerified),
            _CheckRow(label: 'Delivery', verified: result.deliveryConfirmed),
            const Divider(height: 28),
            _CheckRow(
              label: 'Evidence Integrity',
              verified: result.evidenceIntegrity,
              neutralLabel: 'No evidence yet',
            ),
            _CheckRow(label: 'Blockchain Audit', verified: result.blockchainAuditVerified),
            const SizedBox(height: 4),
            Text(
              '${result.blockchainEventCount} blockchain event${result.blockchainEventCount == 1 ? '' : 's'} · '
              '${result.evidenceCount} evidence record${result.evidenceCount == 1 ? '' : 's'} · ${result.network}',
              style: const TextStyle(fontSize: 11, color: Colors.black45),
            ),
            const Divider(height: 28),
            Row(
              children: [
                const Text('Final Status', style: TextStyle(fontWeight: FontWeight.w600)),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: (result.finalStatus == ShipmentStatus.completed ? AppColors.success : AppColors.primaryBlue)
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    result.finalStatus.displayLabel,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                      color: result.finalStatus == ShipmentStatus.completed ? AppColors.success : AppColors.primaryBlue,
                    ),
                  ),
                ),
              ],
            ),
            if (result.hasOpenIssue) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.warning.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.info_outline, size: 16, color: AppColors.warning),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'This shipment has a reported issue under review.',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            const Text(
              'This is a BlockVerify audit/verification record, not a legally recognized certificate.',
              style: TextStyle(fontSize: 11, color: Colors.black38, fontStyle: FontStyle.italic),
            ),
          ],
        ),
      ),
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({required this.label, required this.verified, this.neutralLabel});

  final String label;
  final bool? verified;
  final String? neutralLabel;

  @override
  Widget build(BuildContext context) {
    final IconData icon;
    final Color color;
    final String statusText;
    if (verified == null) {
      icon = Icons.remove_circle_outline;
      color = Colors.black38;
      statusText = neutralLabel ?? 'Pending';
    } else if (verified!) {
      icon = Icons.check_circle;
      color = AppColors.success;
      statusText = 'VERIFIED';
    } else {
      icon = Icons.cancel;
      color = AppColors.error;
      statusText = 'NOT VERIFIED';
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(child: Text(label, style: const TextStyle(fontSize: 14))),
          Text(
            statusText,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );
  }
}
