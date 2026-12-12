import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/block_explorer.dart';
import '../../models/evidence_model.dart';
import '../../models/shipment_event_model.dart';
import '../../services/blockchain_service.dart';
import '../../services/shipment_service.dart';
import '../../services/storage_service.dart';
import '../../theme/app_theme.dart';

enum _VerifyResult { none, checking, match, mismatch, error }

/// The evidence-integrity demonstration required by brief section 35: a
/// real SHA-256 recomputation compared against the hash actually recorded
/// on the blockchain — never a canned result, and never just trusting
/// Firestore's own mirror of that hash.
///
/// On open, this screen looks up which on-chain event this evidence was
/// submitted with, then reads that event's evidenceHash straight from the
/// deployed contract's logs via BlockchainService.getRecordedEvidenceHash
/// (read-only, no signing key). That on-chain value — not Firestore's copy
/// of it — is what "Verify Stored Evidence" and "Compare a Different
/// Photo" actually check against, so the demo is honest about what
/// blockchain immutability is really buying: even if Firestore itself were
/// compromised, the on-chain hash could not be silently changed to match.
class EvidenceIntegrityScreen extends StatefulWidget {
  const EvidenceIntegrityScreen({super.key, required this.evidence, required this.shipmentId});

  final EvidenceModel evidence;
  final String shipmentId;

  @override
  State<EvidenceIntegrityScreen> createState() => _EvidenceIntegrityScreenState();
}

class _EvidenceIntegrityScreenState extends State<EvidenceIntegrityScreen> {
  final _storageService = StorageService();
  final _shipmentService = ShipmentService();
  final _blockchainService = BlockchainService();
  final _picker = ImagePicker();

  _VerifyResult _result = _VerifyResult.none;
  String? _computedHash;
  String? _errorMessage;

  bool _isLoadingOnChain = true;
  String? _onChainHash;
  String? _onChainTxHash;
  String? _onChainLoadError;

  @override
  void initState() {
    super.initState();
    _loadOnChainHash();
  }

  Future<void> _loadOnChainHash() async {
    try {
      final shipment = await _shipmentService.getShipment(widget.shipmentId);
      final events = await _shipmentService.streamEvents(widget.shipmentId).first;

      ShipmentEventModel? matching;
      for (final e in events) {
        if (e.evidenceId == widget.evidence.evidenceId) {
          matching = e;
          break;
        }
      }

      if (shipment == null || matching == null) {
        if (!mounted) return;
        setState(() {
          _isLoadingOnChain = false;
          _onChainLoadError = 'Could not find the matching on-chain event for this evidence.';
        });
        return;
      }

      final onChainHash = await _blockchainService.getRecordedEvidenceHash(
        onChainId: shipment.onChainId,
        eventType: matching.eventType,
      );

      if (!mounted) return;
      setState(() {
        _isLoadingOnChain = false;
        _onChainHash = onChainHash;
        _onChainTxHash = matching!.txHash;
        if (onChainHash == null) {
          _onChainLoadError = 'No matching event log found on-chain yet.';
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoadingOnChain = false;
        _onChainLoadError = 'Could not reach the blockchain right now.';
      });
    }
  }

  /// The authoritative hash to check against: the real on-chain value when
  /// available, falling back to Firestore's mirrored copy only if the
  /// chain couldn't be reached — and the UI always makes clear which one
  /// was actually used.
  String get _authoritativeHash => _onChainHash ?? widget.evidence.sha256Hash;

  bool get _isCheckingOnChain => _onChainHash != null;

  Future<void> _verifyStoredEvidence() async {
    setState(() {
      _result = _VerifyResult.checking;
      _computedHash = null;
      _errorMessage = null;
    });
    try {
      final hash = await _storageService.recomputeHash(widget.evidence.storagePath);
      if (!mounted) return;
      setState(() {
        _computedHash = hash;
        _result = hash == _authoritativeHash ? _VerifyResult.match : _VerifyResult.mismatch;
      });
    } on StorageException catch (e) {
      if (!mounted) return;
      setState(() {
        _result = _VerifyResult.error;
        _errorMessage = e.message;
      });
    }
  }

  Future<void> _compareDifferentPhoto(ImageSource source) async {
    final picked = await _picker.pickImage(source: source);
    if (picked == null || !mounted) return;

    setState(() {
      _result = _VerifyResult.checking;
      _computedHash = null;
      _errorMessage = null;
    });

    final hash = await _storageService.hashLocalFile(File(picked.path));
    if (!mounted) return;
    setState(() {
      _computedHash = hash;
      _result = hash == _authoritativeHash ? _VerifyResult.match : _VerifyResult.mismatch;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Evidence Integrity')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(widget.evidence.downloadUrl, fit: BoxFit.cover),
              ),
            ),
            const SizedBox(height: 16),
            _OnChainHashSection(
              isLoading: _isLoadingOnChain,
              onChainHash: _onChainHash,
              firestoreHash: widget.evidence.sha256Hash,
              loadError: _onChainLoadError,
              txHash: _onChainTxHash,
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: (_result == _VerifyResult.checking || _isLoadingOnChain) ? null : _verifyStoredEvidence,
              icon: const Icon(Icons.verified_outlined),
              label: const Text('Verify Stored Evidence'),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isLoadingOnChain ? null : () => _compareDifferentPhoto(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: const Text('Camera'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isLoadingOnChain ? null : () => _compareDifferentPhoto(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Gallery'),
                  ),
                ),
              ],
            ),
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'Use Camera/Gallery to compare a different photo against the recorded hash — a quick way to demonstrate a mismatch.',
                style: TextStyle(fontSize: 12, color: Colors.black54),
              ),
            ),
            const SizedBox(height: 20),
            _ResultCard(
              result: _result,
              computedHash: _computedHash,
              errorMessage: _errorMessage,
              comparedAgainstChain: _isCheckingOnChain,
            ),
          ],
        ),
      ),
    );
  }
}

class _OnChainHashSection extends StatelessWidget {
  const _OnChainHashSection({
    required this.isLoading,
    required this.onChainHash,
    required this.firestoreHash,
    required this.loadError,
    required this.txHash,
  });

  final bool isLoading;
  final String? onChainHash;
  final String firestoreHash;
  final String? loadError;
  final String? txHash;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.link, size: 16, color: AppColors.primaryBlue),
            const SizedBox(width: 6),
            const Text('On-Chain Recorded Hash', style: TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
        const SizedBox(height: 4),
        if (isLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                SizedBox(width: 8),
                Text('Reading from Sepolia...', style: TextStyle(fontSize: 12, color: Colors.black54)),
              ],
            ),
          )
        else if (onChainHash != null) ...[
          SelectableText(onChainHash!, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
          if (txHash != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: InkWell(
                onTap: () => launchUrl(Uri.parse(BlockExplorer.txUrl(txHash!)), mode: LaunchMode.externalApplication),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'View transaction on Etherscan',
                      style: TextStyle(fontSize: 11, color: AppColors.primaryBlue, fontWeight: FontWeight.w600),
                    ),
                    Icon(Icons.open_in_new, size: 11, color: AppColors.primaryBlue),
                  ],
                ),
              ),
            ),
        ] else
          Text(
            loadError ?? 'Unavailable',
            style: const TextStyle(fontSize: 12, color: AppColors.warning),
          ),
        const SizedBox(height: 12),
        const Text('Firestore-Recorded Hash', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: Colors.black54)),
        const SizedBox(height: 2),
        SelectableText(firestoreHash, style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: Colors.black54)),
      ],
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({
    required this.result,
    required this.computedHash,
    required this.errorMessage,
    required this.comparedAgainstChain,
  });

  final _VerifyResult result;
  final String? computedHash;
  final String? errorMessage;
  final bool comparedAgainstChain;

  @override
  Widget build(BuildContext context) {
    if (result == _VerifyResult.none) return const SizedBox.shrink();

    if (result == _VerifyResult.checking) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (result == _VerifyResult.error) {
      return _Banner(
        color: AppColors.error,
        icon: Icons.error_outline,
        title: 'Verification Failed',
        subtitle: errorMessage ?? 'Please try again.',
      );
    }

    final isMatch = result == _VerifyResult.match;
    final against = comparedAgainstChain ? 'the hash recorded on the blockchain' : "Firestore's recorded hash (the blockchain could not be reached)";
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Banner(
          color: isMatch ? AppColors.success : AppColors.error,
          icon: isMatch ? Icons.check_circle_outline : Icons.warning_amber_rounded,
          title: isMatch ? 'Evidence Integrity Verified' : 'Evidence Integrity Mismatch',
          subtitle: isMatch
              ? 'The computed hash matches $against exactly.'
              : 'The computed hash does NOT match $against — this evidence differs from what was recorded.',
        ),
        const SizedBox(height: 8),
        const Text('Computed Hash', style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        SelectableText(computedHash ?? '', style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.color, required this.icon, required this.title, required this.subtitle});

  final Color color;
  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(color: color, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(subtitle, style: const TextStyle(fontSize: 12, color: Colors.black87)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
