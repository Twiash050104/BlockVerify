import 'package:flutter/material.dart';

import '../../models/enums.dart';
import '../../models/issue_model.dart';
import '../../models/shipment_model.dart';
import '../../models/user_model.dart';
import '../../theme/app_theme.dart';
import '../../widgets/recent_activity_feed.dart';
import '../../widgets/shipment_card.dart';
import '../../widgets/stat_card.dart';
import '../shared/shipment_details_screen.dart';

/// [shipmentsStream]/[issuesStream] are owned and cached by HubHome
/// (created once, not per-rebuild) — see hub_home.dart's doc comment.
class HubDashboard extends StatelessWidget {
  const HubDashboard({
    super.key,
    required this.profile,
    required this.shipmentsStream,
    required this.issuesStream,
  });

  final UserModel profile;
  final Stream<List<ShipmentModel>> shipmentsStream;
  final Stream<List<IssueModel>> issuesStream;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Dashboard')),
      body: StreamBuilder<List<ShipmentModel>>(
        stream: shipmentsStream,
        builder: (context, snapshot) {
          final shipments = snapshot.data ?? [];
          final incoming = shipments.where((s) => s.status == ShipmentStatus.shipped).length;
          final pendingVerification = incoming;
          final completed = shipments
              .where((s) => [
                ShipmentStatus.hubVerified,
                ShipmentStatus.outForDelivery,
                ShipmentStatus.delivered,
                ShipmentStatus.customerConfirmed,
                ShipmentStatus.completed,
              ].contains(s.status))
              .length;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              Text('Welcome, ${profile.name}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 16),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.6,
                children: [
                  StatCard(label: 'Incoming Shipments', value: incoming, color: AppColors.primaryBlue),
                  StatCard(label: 'Pending Verification', value: pendingVerification, color: AppColors.warning),
                  StatCard(label: 'Completed', value: completed, color: AppColors.success),
                  StreamBuilder<List<IssueModel>>(
                    stream: issuesStream,
                    builder: (context, issueSnapshot) =>
                        StatCard(label: 'Issues', value: issueSnapshot.data?.length ?? 0, color: AppColors.error),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              const Row(
                children: [
                  Icon(Icons.bolt, size: 18, color: AppColors.primaryBlue),
                  SizedBox(width: 6),
                  Text('Blockchain Activity', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                ],
              ),
              const SizedBox(height: 12),
              RecentActivityFeed(shipments: shipments),
              const SizedBox(height: 24),
              const Text('Incoming Shipments', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              const SizedBox(height: 12),
              if (shipments.where((s) => s.status == ShipmentStatus.shipped).isEmpty)
                const Text('No shipments awaiting verification.', style: TextStyle(color: Colors.black54))
              else
                for (final s in shipments.where((s) => s.status == ShipmentStatus.shipped))
                  ShipmentCard(
                    key: ValueKey(s.shipmentId),
                    shipment: s,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => ShipmentDetailsScreen(shipmentId: s.shipmentId)),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}
