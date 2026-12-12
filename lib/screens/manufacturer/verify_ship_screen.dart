import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/enums.dart';
import '../../models/evidence_model.dart';
import '../../models/shipment_model.dart';
import '../../services/auth_service.dart';
import '../../services/blockchain_service.dart';
import '../../services/shipment_service.dart';
import '../../services/storage_service.dart';
import '../../theme/app_theme.dart';
import '../shared/evidence_capture_screen.dart';

/// Manufacturer's "Verify & Ship" flow (brief sections 10-11): capture
/// packing evidence, review a confirmation screen, then submit — which
/// records the MANUFACTURER_VERIFIED blockchain event and (per
/// ARCHITECTURE.md section 6) advances the shipment straight to SHIPPED.
class VerifyShipScreen extends StatefulWidget {
  const VerifyShipScreen({super.key, required this.shipment});

  final ShipmentModel shipment;

  @override
  State<VerifyShipScreen> createState() => _VerifyShipScreenState();
}

class _VerifyShipScreenState extends State<VerifyShipScreen> {
  final _authService = AuthService();
  final _shipmentService = ShipmentService();
  final _storageService = StorageService();
  final _blockchainService = BlockchainService();

  EvidenceCaptureResult? _capture;
  bool _isSubmitting = false;
  bool _requestedCapture = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_requestedCapture) {
      _requestedCapture = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _capturEvidence());
    }
  }

  Future<void> _capturEvidence() async {
    final result = await Navigator.of(context).push<EvidenceCaptureResult>(
      MaterialPageRoute(
        builder: (_) => const EvidenceCaptureScreen(
          title: 'Packing Evidence',
          instructions: 'Photograph the sealed, packed product before shipping.',
          notePlaceholder: 'e.g. Package sealed properly. Product is in good condition.',
        ),
      ),
    );
    if (result == null) {
      if (mounted) Navigator.of(context).pop();
      return;
    }
    if (mounted) setState(() => _capture = result);
  }

  Future<void> _submit() async {
    if (_capture == null) return;
    setState(() => _isSubmitting = true);
    try {
      final me = _authService.currentUser!;
      final profile = await _authService.getUserProfile(me.uid);

      final evidenceId = _shipmentService.newEvidenceId(widget.shipment.shipmentId);
      final uploaded = await _storageService.uploadEvidence(
        imageFile: _capture!.imageFile,
        shipmentId: widget.shipment.shipmentId,
        stage: EvidenceStage.manufacturer,
        evidenceId: evidenceId,
      );
      await _shipmentService.saveEvidence(
        widget.shipment.shipmentId,
        EvidenceModel(
          evidenceId: evidenceId,
          stage: EvidenceStage.manufacturer,
          storagePath: uploaded.storagePath,
          downloadUrl: uploaded.downloadUrl,
          sha256Hash: uploaded.sha256Hash,
          perceptualHash: uploaded.perceptualHash,
          note: _capture!.note,
          capturedByUid: me.uid,
          capturedByName: profile?.name ?? me.email ?? 'Unknown',
          timestamp: DateTime.now(),
        ),
      );

      await _blockchainService.verifyManufacturer(
        shipmentId: widget.shipment.shipmentId,
        evidenceId: evidenceId,
        note: _capture!.note,
      );

      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.check_circle, color: AppColors.success),
              SizedBox(width: 8),
              Text('Manufacturer Verified'),
            ],
          ),
          content: const Text('Blockchain Transaction: Confirmed\n\nThe customer can now see this shipment as Packed & Verified.'),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done')),
          ],
        ),
      );
      if (mounted) Navigator.of(context).pop();
    } on StorageException catch (e) {
      _showError(e.message);
    } on BlockchainException catch (e) {
      _showError(e.message);
    } catch (_) {
      _showError('Verification failed. Please try again.');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Verify & Ship')),
      body: _capture == null
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const Text('Review before submitting', style: TextStyle(color: Colors.black54)),
                  const SizedBox(height: 16),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: AspectRatio(
                      aspectRatio: 4 / 3,
                      child: Image.file(_capture!.imageFile, fit: BoxFit.cover),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _Row('Shipment ID', widget.shipment.shipmentId),
                          _Row('Product', widget.shipment.productName),
                          if (_capture!.note != null) _Row('Note', _capture!.note!),
                          _Row('Timestamp', DateFormat.yMMMd().add_jm().format(DateTime.now())),
                          _Row('Manufacturer', widget.shipment.manufacturerName),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: _isSubmitting ? null : _submit,
                    child: _isSubmitting
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Text('Submit Verification'),
                  ),
                ],
              ),
            ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 110, child: Text(label, style: const TextStyle(color: Colors.black54, fontSize: 13))),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }
}
