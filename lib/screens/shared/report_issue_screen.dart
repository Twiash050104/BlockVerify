import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../models/enums.dart';
import '../../models/evidence_model.dart';
import '../../models/shipment_model.dart';
import '../../services/auth_service.dart';
import '../../services/blockchain_service.dart';
import '../../services/shipment_service.dart';
import '../../services/storage_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/issue_id_generator.dart';

/// Shared "Report Issue" flow for all three roles (brief sections 15, 20).
/// The reporter's role becomes the issue's originStage automatically — it
/// is never a field the user picks, which is what keeps origin trustworthy
/// (brief section 16).
class ReportIssueScreen extends StatefulWidget {
  const ReportIssueScreen({
    super.key,
    required this.shipment,
    required this.reporterRole,
    this.initialIssueType,
  });

  final ShipmentModel shipment;
  final UserRole reporterRole;
  final IssueType? initialIssueType;

  @override
  State<ReportIssueScreen> createState() => _ReportIssueScreenState();
}

class _ReportIssueScreenState extends State<ReportIssueScreen> {
  final _picker = ImagePicker();
  final _descriptionController = TextEditingController();
  final _authService = AuthService();
  final _shipmentService = ShipmentService();
  final _storageService = StorageService();
  final _blockchainService = BlockchainService();

  late IssueType _issueType = widget.initialIssueType ?? IssueType.damaged;
  File? _imageFile;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(source: source, maxWidth: 1600, imageQuality: 70);
      if (picked != null && mounted) setState(() => _imageFile = File(picked.path));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not access the camera. Please check app permissions.')),
      );
    }
  }

  Future<void> _submit() async {
    if (_descriptionController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please describe the issue.')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final me = _authService.currentUser!;
      final profile = await _authService.getUserProfile(me.uid);

      String? evidenceId;
      if (_imageFile != null) {
        evidenceId = _shipmentService.newEvidenceId(widget.shipment.shipmentId);
        final uploaded = await _storageService.uploadEvidence(
          imageFile: _imageFile!,
          shipmentId: widget.shipment.shipmentId,
          stage: EvidenceStage.values.byName(widget.reporterRole.name),
          evidenceId: evidenceId,
        );
        await _shipmentService.saveEvidence(
          widget.shipment.shipmentId,
          EvidenceModel(
            evidenceId: evidenceId,
            stage: EvidenceStage.values.byName(widget.reporterRole.name),
            storagePath: uploaded.storagePath,
            downloadUrl: uploaded.downloadUrl,
            sha256Hash: uploaded.sha256Hash,
            perceptualHash: uploaded.perceptualHash,
            note: _descriptionController.text.trim(),
            capturedByUid: me.uid,
            capturedByName: profile?.name ?? me.email ?? 'Unknown',
            timestamp: DateTime.now(),
          ),
        );
      }

      final issueId = await IssueIdGenerator(FirebaseFirestore.instance).generate();

      await _blockchainService.reportIssue(
        issueId: issueId,
        shipmentId: widget.shipment.shipmentId,
        issueType: _issueType,
        description: _descriptionController.text.trim(),
        evidenceId: evidenceId,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Issue $issueId reported.')),
      );
      Navigator.of(context).pop();
    } on BlockchainException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } on StorageException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not report the issue. Please try again.')),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Report Issue')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Shipment ${widget.shipment.shipmentId}', style: const TextStyle(color: Colors.black54)),
            const SizedBox(height: 16),
            const Text('Issue Type', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final type in IssueType.values)
                  ChoiceChip(
                    label: Text(type.displayLabel),
                    selected: _issueType == type,
                    onSelected: (_) => setState(() => _issueType = type),
                    selectedColor: AppColors.primaryBlue.withValues(alpha: 0.15),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _descriptionController,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
            const SizedBox(height: 20),
            const Text('Evidence (optional)', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            AspectRatio(
              aspectRatio: 4 / 3,
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F1F3),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.black12),
                ),
                clipBehavior: Clip.antiAlias,
                child: _imageFile == null
                    ? const Center(child: Icon(Icons.camera_alt_outlined, size: 40, color: Colors.black26))
                    : Image.file(_imageFile!, fit: BoxFit.cover),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickImage(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: const Text('Camera'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickImage(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Gallery'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _isSubmitting ? null : _submit,
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
              child: _isSubmitting
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Submit Issue'),
            ),
          ],
        ),
      ),
    );
  }
}
