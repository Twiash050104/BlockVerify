import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/enums.dart';
import '../../models/evidence_model.dart';
import '../../models/shipment_event_model.dart';
import '../../models/shipment_model.dart';
import '../../models/user_model.dart';
import '../../services/auth_service.dart';
import '../../services/shipment_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/qr_fingerprint.dart';
import '../../utils/shipment_integrity_checker.dart';
import '../../widgets/pop_in.dart';
import '../../widgets/evidence_view.dart';
import '../../widgets/on_chain_status_card.dart';
import '../../widgets/shipment_qr_code.dart';
import '../../widgets/status_timeline.dart';
import '../customer/confirm_delivery_screen.dart';
import '../hub/verify_package_screen.dart';
import '../manufacturer/verify_ship_screen.dart';
import 'evidence_integrity_screen.dart';
import 'issues_list_screen.dart';
import 'report_issue_screen.dart';
import 'verification_record_screen.dart';

/// The single shared shipment details screen (brief sections 10-19): shows
/// the header, supply-chain timeline, evidence per stage, and the correct
/// action button for whichever role/status combination is currently
/// viewing it. This is intentionally one screen rather than three near
/// duplicates — see ARCHITECTURE.md section 3.
class ShipmentDetailsScreen extends StatefulWidget {
  const ShipmentDetailsScreen({super.key, required this.shipmentId, this.scannedPayload});

  final String shipmentId;

  /// Set when this screen was opened by scanning a fingerprinted QR code
  /// (see ScanShipmentScreen), so the QR's embedded checkpoint can be
  /// compared against the shipment's current on-chain state.
  final QrPayload? scannedPayload;

  @override
  State<ShipmentDetailsScreen> createState() => _ShipmentDetailsScreenState();
}

class _ShipmentDetailsScreenState extends State<ShipmentDetailsScreen> {
  final _authService = AuthService();
  final _shipmentService = ShipmentService();

  UserModel? _me;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final uid = _authService.currentUser?.uid;
    if (uid == null) return;
    final profile = await _authService.getUserProfile(uid);
    if (mounted) setState(() => _me = profile);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.shipmentId)),
      body: StreamBuilder<ShipmentModel?>(
        stream: _shipmentService.streamShipment(widget.shipmentId),
        builder: (context, shipmentSnapshot) {
          if (shipmentSnapshot.connectionState == ConnectionState.waiting || _me == null) {
            return const Center(child: CircularProgressIndicator());
          }
          final shipment = shipmentSnapshot.data;
          if (shipment == null) {
            return const Center(child: Text('Shipment not found.'));
          }

          return StreamBuilder<List<ShipmentEventModel>>(
            stream: _shipmentService.streamEvents(widget.shipmentId),
            builder: (context, eventsSnapshot) {
              final events = eventsSnapshot.data ?? [];

              return StreamBuilder<List<EvidenceModel>>(
                stream: _shipmentService.streamEvidence(widget.shipmentId),
                builder: (context, evidenceSnapshot) {
                  final evidence = evidenceSnapshot.data ?? [];
                  final warnings = ShipmentIntegrityChecker.check(
                    status: shipment.status,
                    events: events,
                    evidence: evidence,
                  );

                  return ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _HeaderCard(shipment: shipment),
                      const SizedBox(height: 12),
                      OnChainStatusCard(onChainId: shipment.onChainId),
                      const SizedBox(height: 12),
                      ShipmentQrCode(shipment: shipment, events: events),
                      if (widget.scannedPayload != null) ...[
                        const SizedBox(height: 12),
                        _QrVerificationBanner(scanned: widget.scannedPayload!, shipment: shipment, events: events),
                      ],
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => VerificationRecordScreen(shipmentId: shipment.shipmentId),
                          ),
                        ),
                        icon: const Icon(Icons.fact_check_outlined),
                        label: const Text('View Verification Record'),
                      ),
                      if (shipment.hasOpenIssue) _OpenIssueBanner(shipmentId: shipment.shipmentId),
                      const SizedBox(height: 20),
                      const Text('Supply Chain Timeline',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                      const SizedBox(height: 12),
                      if (warnings.isNotEmpty) ...[
                        _IntegrityWarningsBanner(warnings: warnings),
                        const SizedBox(height: 16),
                      ],
                      StatusTimeline(currentStatus: shipment.status, events: events),
                      const SizedBox(height: 12),
                      const Text('Evidence', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                      const SizedBox(height: 12),
                      if (evidence.isEmpty)
                        const Text('No evidence captured yet.', style: TextStyle(color: Colors.black54))
                      else
                        Column(
                          children: [
                            for (final e in evidence)
                              EvidenceView(
                                key: ValueKey(e.evidenceId),
                                evidence: e,
                                onVerifyIntegrity: () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => EvidenceIntegrityScreen(
                                      evidence: e,
                                      shipmentId: widget.shipmentId,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => IssuesListScreen(
                              title: 'Issues on ${shipment.shipmentId}',
                              issues: IssuesListScreen.serviceForShipment(
                                shipmentId: shipment.shipmentId,
                                viewerRole: _me!.role,
                                viewerUid: _me!.uid,
                              ),
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.flag_outlined),
                        label: const Text('View Issues'),
                      ),
                      const SizedBox(height: 24),
                      _buildActionArea(shipment),
                    ],
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildActionArea(ShipmentModel shipment) {
    final me = _me!;
    final isParticipant =
        me.uid == shipment.manufacturerId || me.uid == shipment.hubId || me.uid == shipment.customerId;
    if (!isParticipant) return const SizedBox.shrink();

    final actions = <Widget>[];

    if (me.role == UserRole.manufacturer &&
        me.uid == shipment.manufacturerId &&
        shipment.status == ShipmentStatus.created) {
      actions.add(
        ElevatedButton.icon(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => VerifyShipScreen(shipment: shipment)),
          ),
          icon: const Icon(Icons.verified_outlined),
          label: const Text('Verify & Ship'),
        ),
      );
    }

    if (me.role == UserRole.hub && me.uid == shipment.hubId && shipment.status == ShipmentStatus.shipped) {
      actions.add(
        ElevatedButton.icon(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => VerifyPackageScreen(shipment: shipment)),
          ),
          icon: const Icon(Icons.fact_check_outlined),
          label: const Text('Verify Package'),
        ),
      );
    }

    if (me.role == UserRole.customer &&
        me.uid == shipment.customerId &&
        shipment.status == ShipmentStatus.outForDelivery) {
      actions.add(
        ElevatedButton.icon(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => ConfirmDeliveryScreen(shipment: shipment)),
          ),
          icon: const Icon(Icons.local_shipping_outlined),
          label: const Text('Confirm Delivery'),
        ),
      );
    }

    if (shipment.status != ShipmentStatus.completed) {
      actions.add(
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ReportIssueScreen(shipment: shipment, reporterRole: me.role),
            ),
          ),
          icon: const Icon(Icons.report_problem_outlined, color: AppColors.error),
          label: const Text('Report Issue', style: TextStyle(color: AppColors.error)),
          style: OutlinedButton.styleFrom(side: const BorderSide(color: AppColors.error)),
        ),
      );
    }

    if (actions.isEmpty) return const SizedBox.shrink();

    return Column(
      children: [
        for (var i = 0; i < actions.length; i++) ...[
          SizedBox(width: double.infinity, child: actions[i]),
          if (i != actions.length - 1) const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({required this.shipment});

  final ShipmentModel shipment;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(shipment.productName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            if (shipment.productDescription.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(shipment.productDescription, style: const TextStyle(color: Colors.black54)),
            ],
            const Divider(height: 24),
            _InfoRow(label: 'Quantity', value: '${shipment.quantity}'),
            _InfoRow(label: 'Order Reference', value: shipment.orderReference),
            _InfoRow(label: 'Manufacturer', value: shipment.manufacturerName),
            _InfoRow(label: 'Hub', value: '${shipment.hubName} (${shipment.destinationHub})'),
            _InfoRow(label: 'Customer', value: shipment.customerName),
            _InfoRow(label: 'Created', value: DateFormat.yMMMd().add_jm().format(shipment.createdAt)),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 120, child: Text(label, style: const TextStyle(color: Colors.black54, fontSize: 13))),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }
}

/// Shown when this screen was opened by scanning a fingerprinted QR code.
/// Recomputes the expected fingerprint from the shipment's current status
/// and latest confirmed transaction, and compares it against what was
/// embedded in the scanned code (see QrFingerprint) — a real, deterministic
/// check, not a heuristic.
class _QrVerificationBanner extends StatelessWidget {
  const _QrVerificationBanner({required this.scanned, required this.shipment, required this.events});

  final QrPayload scanned;
  final ShipmentModel shipment;
  final List<ShipmentEventModel> events;

  @override
  Widget build(BuildContext context) {
    final expectedFingerprint = QrFingerprint.recompute(
      shipmentId: shipment.shipmentId,
      status: shipment.status,
      latestConfirmedTxHash: QrFingerprint.latestConfirmedTxHash(events),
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
                      ? 'This label was printed at the shipment\'s current checkpoint (${shipment.status.displayLabel}) and its fingerprint still matches.'
                      : 'This label was printed when the shipment was "${scanned.status.displayLabel}" — it is now "${shipment.status.displayLabel}". If that progression is expected, this is just an old label. If not, treat it as a possible tampered or reused label.',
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

/// Product feature #6 — rule-based, deterministic exception detection.
/// Only ever appears when ShipmentIntegrityChecker finds a real
/// inconsistency in the shipment's own recorded data (a missing expected
/// event, an unconfirmed transaction the shipment progressed past, or
/// events out of chronological order) — never a prediction or guess.
class _IntegrityWarningsBanner extends StatelessWidget {
  const _IntegrityWarningsBanner({required this.warnings});

  final List<String> warnings;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.report_gmailerrorred, color: AppColors.error, size: 18),
              SizedBox(width: 8),
              Text(
                'Data Integrity Check',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppColors.error),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final warning in warnings)
            Padding(
              key: ValueKey(warning),
              padding: const EdgeInsets.only(top: 4),
              child: Text('⚠ $warning', style: const TextStyle(fontSize: 12)),
            ),
        ],
      ),
    );
  }
}

class _OpenIssueBanner extends StatelessWidget {
  const _OpenIssueBanner({required this.shipmentId});

  final String shipmentId;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
      ),
      child: const Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: AppColors.warning, size: 20),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'This shipment has an open issue. See the Issues section below for details.',
              style: TextStyle(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
