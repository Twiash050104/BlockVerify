import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../models/shipment_event_model.dart';
import '../models/shipment_model.dart';
import '../theme/app_theme.dart';
import '../utils/qr_fingerprint.dart';
import 'pop_in.dart';

/// The physical-to-digital link for a shipment (product feature #1): a QR
/// code encoding the BlockVerify shipment ID plus a fingerprint tying it to
/// the shipment's current on-chain status and the real confirmed
/// transaction that produced it (see QrFingerprint). Meant to be printed on
/// the physical package label. Scanning it (see ScanShipmentScreen) opens
/// that shipment directly and checks whether the label still matches its
/// on-chain record.
class ShipmentQrCode extends StatelessWidget {
  const ShipmentQrCode({super.key, required this.shipment, required this.events});

  final ShipmentModel shipment;
  final List<ShipmentEventModel> events;

  @override
  Widget build(BuildContext context) {
    final latestConfirmedTxHash = QrFingerprint.latestConfirmedTxHash(events);
    final data = QrFingerprint.encode(
      shipmentId: shipment.shipmentId,
      status: shipment.status,
      latestConfirmedTxHash: latestConfirmedTxHash,
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: const [
                Icon(Icons.qr_code_2, size: 18, color: AppColors.primaryBlue),
                SizedBox(width: 8),
                Text('Shipment QR Code', style: TextStyle(fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              latestConfirmedTxHash == null
                  ? 'Print on the package label — scanning it opens this shipment instantly.'
                  : 'Fingerprinted to this shipment\'s current on-chain checkpoint — scanning it will flag a label that no longer matches.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
            const SizedBox(height: 16),
            PopIn(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: Colors.black12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: QrImageView(
                  data: data,
                  version: QrVersions.auto,
                  size: 180,
                  gapless: true,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(shipment.shipmentId, style: const TextStyle(fontFamily: 'monospace', fontSize: 12, color: Colors.black54)),
          ],
        ),
      ),
    );
  }
}
