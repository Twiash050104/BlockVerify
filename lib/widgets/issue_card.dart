import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/enums.dart';
import '../models/issue_model.dart';
import '../theme/app_theme.dart';

class IssueCard extends StatelessWidget {
  const IssueCard({super.key, required this.issue, required this.onTap});

  final IssueModel issue;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(issue.issueId, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  ),
                  _StatusChip(status: issue.status),
                ],
              ),
              const SizedBox(height: 6),
              Text(issue.issueType.displayLabel, style: const TextStyle(fontSize: 14)),
              const SizedBox(height: 4),
              Text(issue.shipmentId, style: const TextStyle(fontSize: 12, color: Colors.black54)),
              const SizedBox(height: 8),
              Row(
                children: [
                  _OriginChip(origin: issue.originStage),
                  const Spacer(),
                  Text(
                    DateFormat.yMMMd().format(issue.createdAt),
                    style: const TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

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
      child: Text(status.displayLabel, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
    );
  }
}

/// Always visible — brief section 16 requires issue origin to never be
/// hidden or reassigned.
class _OriginChip extends StatelessWidget {
  const _OriginChip({required this.origin});

  final IssueOriginStage origin;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.black26),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        'Origin: ${origin.displayLabel}',
        style: const TextStyle(fontSize: 11, color: Colors.black54, fontWeight: FontWeight.w500),
      ),
    );
  }
}
