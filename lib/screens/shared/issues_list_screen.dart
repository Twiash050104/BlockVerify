import 'package:flutter/material.dart';

import '../../models/enums.dart';
import '../../models/issue_model.dart';
import '../../services/issue_service.dart';
import '../../widgets/issue_card.dart';
import 'issue_details_screen.dart';

/// Generic issues list, reused for each role's "Issues" tab and for the
/// "View Issues" link on a shipment's details screen.
class IssuesListScreen extends StatelessWidget {
  const IssuesListScreen({
    super.key,
    required this.title,
    required this.issues,
    this.emptyMessage = 'No issues yet.',
  });

  final String title;
  final Stream<List<IssueModel>> issues;
  final String emptyMessage;

  /// [viewerRole] is whichever role is currently viewing this shipment's
  /// issues (manufacturer/hub/customer) — see IssueService.streamForShipment
  /// for why the query needs to know this.
  static Stream<List<IssueModel>> serviceForShipment({
    required String shipmentId,
    required UserRole viewerRole,
    required String viewerUid,
  }) {
    final field = switch (viewerRole) {
      UserRole.manufacturer => 'manufacturerId',
      UserRole.hub => 'hubId',
      UserRole.customer => 'customerId',
    };
    return IssueService().streamForShipment(
      shipmentId: shipmentId,
      participantField: field,
      participantUid: viewerUid,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: StreamBuilder<List<IssueModel>>(
        stream: issues,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('Could not load issues: ${snapshot.error}'));
          }
          final list = snapshot.data ?? [];
          if (list.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.check_circle_outline, size: 48, color: Colors.black26),
                    const SizedBox(height: 12),
                    Text(
                      emptyMessage,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.black54),
                    ),
                  ],
                ),
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            // Built eagerly, not ListView.builder — see shipment_list_screen.dart
            // for why (avoids a still-open Flutter framework bug with lazy
            // lists fed by fast-changing StreamBuilder data).
            children: [
              for (final issue in list)
                IssueCard(
                  key: ValueKey(issue.issueId),
                  issue: issue,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => IssueDetailsScreen(issueId: issue.issueId)),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
