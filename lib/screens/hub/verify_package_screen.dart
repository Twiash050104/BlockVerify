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

enum _PackageCondition { good, damaged, tampered, wrongItem, missingItem }

extension on _PackageCondition {
  String get label => switch (this) {
    _PackageCondition.good => 'Good / No Issue',
    _PackageCondition.damaged => 'Damaged',
    _PackageCondition.tampered => 'Tampered',
    _PackageCondition.wrongItem => 'Wrong Item',
    _PackageCondition.missingItem => 'Missing Item',
  };

  IssueType? get asIssueType => switch (this) {
    _PackageCondition.good => null,
    _PackageCondition.damaged => IssueType.damaged,
    _PackageCondition.tampered => IssueType.tampered,
    _PackageCondition.wrongItem => IssueType.wrongItem,
    _PackageCondition.missingItem => IssueType.missingItem,
  };
}

/// Hub's "Verify Package" flow (brief section 14): capture inspection
/// evidence, then choose the package condition. Good/No Issue submits the
/// verification straight to the blockchain; any problem condition routes
/// into the shared Report Issue flow instead (brief section 15).
class VerifyPackageScreen extends StatefulWidget {
  const VerifyPackageScreen({super.key, required this.shipment});

  final ShipmentModel shipment;

  @override
  State<VerifyPackageScreen> createState() => _VerifyPackageScreenState();
}

class _VerifyPackageScreenState extends State<VerifyPackageScreen> {
  final _authService = AuthService();
  final _shipmentService = ShipmentService();
  final _storageService = StorageService();
  final _blockchainService = BlockchainService();

  EvidenceCaptureResult? _capture;
  _PackageCondition _condition = _PackageCondition.good;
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
          title: 'Inspection Evidence',
          instructions: 'Photograph the package as received at the hub.',
          notePlaceholder: 'Inspection note',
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

    final issueType = _condition.asIssueType;
    if (issueType != null) {
      // Problem condition — hand off to the shared Report Issue flow,
      // pre-filled with this condition and the evidence already captured.
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => ReportIssueScreen(
            shipment: widget.shipment,
            reporterRole: UserRole.hub,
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

      final evidenceId = _shipmentService.newEvidenceId(widget.shipment.shipmentId);
      final uploaded = await _storageService.uploadEvidence(
        imageFile: _capture!.imageFile,
        shipmentId: widget.shipment.shipmentId,
        stage: EvidenceStage.hub,
        evidenceId: evidenceId,
      );
      await _shipmentService.saveEvidence(
        widget.shipment.shipmentId,
        EvidenceModel(
          evidenceId: evidenceId,
          stage: EvidenceStage.hub,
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

      await _blockchainService.verifyAtHub(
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
              Text('Verified by Hub'),
            ],
          ),
          content: const Text('Blockchain Transaction: Confirmed\n\nThe customer can now see this shipment as Verified by Hub.'),
          actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done'))],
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
      appBar: AppBar(title: const Text('Verify Package')),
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
                  const Text('Package Condition', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  const SizedBox(height: 8),
                  RadioGroup<_PackageCondition>(
                    groupValue: _condition,
                    onChanged: (v) => setState(() => _condition = v!),
                    child: Column(
                      children: [
                        for (final condition in _PackageCondition.values)
                          RadioListTile<_PackageCondition>(
                            value: condition,
                            title: Text(condition.label),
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
                      backgroundColor: _condition == _PackageCondition.good ? AppColors.primaryBlue : AppColors.error,
                    ),
                    child: _isSubmitting
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : Text(_condition == _PackageCondition.good ? 'Submit Verification' : 'Continue to Report Issue'),
                  ),
                ],
              ),
            ),
    );
  }
}
