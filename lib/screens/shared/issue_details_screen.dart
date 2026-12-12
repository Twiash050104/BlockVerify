import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/block_explorer.dart';
import '../../models/enums.dart';
import '../../models/evidence_model.dart';
import '../../models/issue_model.dart';
import '../../models/user_model.dart';
import '../../services/auth_service.dart';
import '../../services/blockchain_service.dart';
import '../../services/issue_service.dart';
import '../../services/shipment_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/evidence_view.dart';
import 'evidence_integrity_screen.dart';

class IssueDetailsScreen extends StatefulWidget {
  const IssueDetailsScreen({super.key, required this.issueId});

  final String issueId;

  @override
  State<IssueDetailsScreen> createState() => _IssueDetailsScreenState();
}

class _IssueDetailsScreenState extends State<IssueDetailsScreen> {
  final _authService = AuthService();
  final _issueService = IssueService();
  final _shipmentService = ShipmentService();
  final _blockchainService = BlockchainService();

  UserModel? _me;
  bool _isSubmitting = false;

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

  Future<void> _moveToUnderReview() => _runAction(() => _blockchainService.updateIssueStatus(issueId: widget.issueId));

  Future<void> _resolve(IssueModel issue) async {
    final note = await showDialog<String>(
      context: context,
      builder: (context) => _ResolutionDialog(),
    );
    if (note == null || !mounted) return;
    await _runAction(
      () => _blockchainService.resolveIssue(issueId: widget.issueId, resolutionNote: note.isEmpty ? null : note),
    );
  }

  Future<void> _runAction(Future<void> Function() action) async {
    if (!mounted) return;
    setState(() => _isSubmitting = true);
    try {
      await action();
    } on BlockchainException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.issueId)),
      body: StreamBuilder<IssueModel?>(
        stream: _issueService.streamIssue(widget.issueId),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting || _me == null) {
            return const Center(child: CircularProgressIndicator());
          }
          final issue = snapshot.data;
          if (issue == null) {
            return const Center(child: Text('Issue not found.'));
          }

          // UserRole and IssueOriginStage enum names match 1:1
          // (manufacturer/hub/customer) — see IssueOriginStageX.fromUserRole.
          final canAct = _me!.role.name == issue.originStage.name;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              issue.issueType.displayLabel,
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                            ),
                          ),
                          _StatusBadge(status: issue.status),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(issue.description),
                      const Divider(height: 24),
                      _InfoRow(label: 'Shipment', value: issue.shipmentId),
                      _InfoRow(label: 'Origin', value: issue.originStage.displayLabel),
                      _InfoRow(label: 'Reported By', value: issue.reportedByName),
                      _InfoRow(label: 'Reported', value: DateFormat.yMMMd().add_jm().format(issue.createdAt)),
                      if (issue.resolutionNote != null)
                        _InfoRow(label: 'Resolution', value: issue.resolutionNote!),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              const Text('Resolution History', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              const SizedBox(height: 12),
              StreamBuilder<List<IssueStatusHistoryEntry>>(
                stream: _issueService.streamStatusHistory(widget.issueId),
                builder: (context, historySnapshot) {
                  final history = historySnapshot.data ?? [];
                  if (history.isEmpty) {
                    return const Text(
                      'No status changes recorded yet — this issue is still OPEN.',
                      style: TextStyle(fontSize: 12, color: Colors.black54),
                    );
                  }
                  return Column(
                    children: [
                      for (final entry in history)
                        _StatusHistoryRow(key: ValueKey(entry.entryId), entry: entry),
                    ],
                  );
                },
              ),
              if (issue.evidenceId != null) ...[
                const SizedBox(height: 20),
                const Text('Evidence', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                const SizedBox(height: 12),
                FutureBuilder<EvidenceModel?>(
                  future: _shipmentService.getEvidence(issue.shipmentId, issue.evidenceId!),
                  builder: (context, evidenceSnapshot) {
                    final evidence = evidenceSnapshot.data;
                    if (evidence == null) return const SizedBox.shrink();
                    return EvidenceView(
                      evidence: evidence,
                      onVerifyIntegrity: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => EvidenceIntegrityScreen(
                            evidence: evidence,
                            shipmentId: issue.shipmentId,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
              if (canAct && issue.status != IssueStatus.resolved) ...[
                const SizedBox(height: 20),
                if (issue.status == IssueStatus.open)
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: _isSubmitting ? null : _moveToUnderReview,
                      child: const Text('Move to Under Review'),
                    ),
                  ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isSubmitting ? null : () => _resolve(issue),
                    style: ElevatedButton.styleFrom(backgroundColor: AppColors.success),
                    child: const Text('Resolve Issue'),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _ResolutionDialog extends StatefulWidget {
  @override
  State<_ResolutionDialog> createState() => _ResolutionDialogState();
}

class _ResolutionDialogState extends State<_ResolutionDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Resolve Issue'),
      content: TextField(
        controller: _controller,
        maxLines: 3,
        decoration: const InputDecoration(labelText: 'Resolution note (optional)'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        ElevatedButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text('Resolve'),
        ),
      ],
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final IssueStatus status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      IssueStatus.open => AppColors.error,
      IssueStatus.underReview => AppColors.warning,
      IssueStatus.resolved => AppColors.success,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
      child: Text(status.displayLabel, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

class _StatusHistoryRow extends StatelessWidget {
  const _StatusHistoryRow({super.key, required this.entry});

  final IssueStatusHistoryEntry entry;

  @override
  Widget build(BuildContext context) {
    final color = switch (entry.status) {
      IssueStatus.open => AppColors.error,
      IssueStatus.underReview => AppColors.warning,
      IssueStatus.resolved => AppColors.success,
    };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(Icons.circle, size: 10, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.status.displayLabel,
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: color),
                ),
                Text(
                  '${entry.actorName} · ${DateFormat.yMMMd().add_jm().format(entry.timestamp)}',
                  style: const TextStyle(fontSize: 12, color: Colors.black54),
                ),
                if (entry.txHash != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: InkWell(
                      onTap: () => launchUrl(
                        Uri.parse(BlockExplorer.txUrl(entry.txHash!)),
                        mode: LaunchMode.externalApplication,
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.link, size: 12, color: AppColors.primaryBlue),
                          SizedBox(width: 3),
                          Text(
                            'View on Blockchain',
                            style: TextStyle(fontSize: 11, color: AppColors.primaryBlue, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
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
          SizedBox(width: 110, child: Text(label, style: const TextStyle(color: Colors.black54, fontSize: 13))),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }
}
