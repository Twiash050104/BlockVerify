import 'package:flutter/material.dart';

import '../../models/enums.dart';
import '../../models/evidence_model.dart';
import '../../models/shipment_model.dart';
import '../../services/auth_service.dart';
import '../../services/blockchain_service.dart';
import '../../services/shipment_service.dart';
import '../../services/storage_service.dart';
import '../../theme/app_theme.dart';
import '../shared/evidence_capture_screen.dart';
import '../shared/report_issue_screen.dart';

enum _DeliveryOutcome { correct, damaged, incorrect, otherIssue }

extension on _DeliveryOutcome {
  String get label => switch (this) {
    _DeliveryOutcome.correct => 'Correct Product',
    _DeliveryOutcome.damaged => 'Damaged',
    _DeliveryOutcome.incorrect => 'Incorrect Product',
    _DeliveryOutcome.otherIssue => 'Other Issue',
  };

  IssueType? get asIssueType => switch (this) {
    _DeliveryOutcome.correct => null,
    _DeliveryOutcome.damaged => IssueType.damaged,
    _DeliveryOutcome.incorrect => IssueType.wrongItem,
    _DeliveryOutcome.otherIssue => IssueType.other,
  };
}

/// Customer's "Confirm Delivery" flow (brief sections 19-20): capture a
/// final received-product photo, then confirm it's correct (which records
/// CUSTOMER_CONFIRMED and completes the shipment) or flag a problem (which
/// routes into the shared Report Issue flow instead).
class ConfirmDeliveryScreen extends StatefulWidget {
  const ConfirmDeliveryScreen({super.key, required this.shipment});

  final ShipmentModel shipment;

  @override
  State<ConfirmDeliveryScreen> createState() => _ConfirmDeliveryScreenState();
}

class _ConfirmDeliveryScreenState extends State<ConfirmDeliveryScreen> {
  final _authService = AuthService();
  final _shipmentService = ShipmentService();
  final _storageService = StorageService();
  final _blockchainService = BlockchainService();

  EvidenceCaptureResult? _capture;
  _DeliveryOutcome _outcome = _DeliveryOutcome.correct;
  bool _isSubmitting = false;
  bool _requestedCapture = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_requestedCapture) {
      _requestedCapture = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _captureEvidence());
    }
  }

  Future<void> _captureEvidence() async {
    final result = await Navigator.of(context).push<EvidenceCaptureResult>(
      MaterialPageRoute(
        builder: (_) => const EvidenceCaptureScreen(
          title: 'Delivery Evidence',
          instructions: 'Photograph the product as received.',
          notePlaceholder: 'Comment (optional)',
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

    final issueType = _outcome.asIssueType;
    if (issueType != null) {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => ReportIssueScreen(
            shipment: widget.shipment,
            reporterRole: UserRole.customer,
            initialIssueType: issueType,
          ),
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final me = _authService.currentUser!;
      final profile = await _authService.getUserProfile(me.uid);

      final evidenceId = _shipmentService.newEvidenceId(
        widget.shipment.shipmentId,
      );
      final uploaded = await _storageService.uploadEvidence(
        imageFile: _capture!.imageFile,
        shipmentId: widget.shipment.shipmentId,
        stage: EvidenceStage.customer,
        evidenceId: evidenceId,
      );
      await _shipmentService.saveEvidence(
        widget.shipment.shipmentId,
        EvidenceModel(
          evidenceId: evidenceId,
          stage: EvidenceStage.customer,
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

      await _blockchainService.customerConfirm(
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
              Text('Delivery Confirmed'),
            ],
          ),
          content: const Text(
            'Blockchain Transaction: Confirmed\n\nThis shipment is now Completed.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Done'),
            ),
          ],
        ),
      );
      if (mounted) Navigator.of(context).pop();
    } on StorageException catch (e) {
      _showError(e.message);
    } on BlockchainException catch (e) {
      _showError(e.message);
    } catch (_) {
      _showError('Confirmation failed. Please try again.');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Confirm Delivery')),
      body: _capture == null
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: AspectRatio(
                      aspectRatio: 4 / 3,
                      child: Image.file(_capture!.imageFile, fit: BoxFit.cover),
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Is this correct?',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                  ),
                  const SizedBox(height: 8),
                  RadioGroup<_DeliveryOutcome>(
                    groupValue: _outcome,
                    onChanged: (v) => setState(() => _outcome = v!),
                    child: Column(
                      children: [
                        for (final outcome in _DeliveryOutcome.values)
                          RadioListTile<_DeliveryOutcome>(
                            value: outcome,
                            title: Text(outcome.label),
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            activeColor: AppColors.primaryBlue,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: _isSubmitting ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _outcome == _DeliveryOutcome.correct
                          ? AppColors.primaryBlue
                          : AppColors.error,
                    ),
                    child: _isSubmitting
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            _outcome == _DeliveryOutcome.correct
                                ? 'Confirm Delivery'
                                : 'Continue to Report Issue',
                          ),
                  ),
                ],
              ),
            ),
    );
  }
}
