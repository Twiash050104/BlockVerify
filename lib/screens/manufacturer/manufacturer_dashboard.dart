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
import 'create_shipment_screen.dart';
import 'manage_products_screen.dart';

/// [shipmentsStream]/[issuesStream] are owned and cached by ManufacturerHome
/// (created once, not per-rebuild) and shared with the Shipments/Issues
/// tabs — see manufacturer_home.dart for why this matters: creating a new
/// `.snapshots()` Stream inline in build() causes StreamBuilder to tear
/// down and resubscribe on every rebuild, which under IndexedStack (all
/// four tabs mounted at once) becomes constant resubscription churn.
class ManufacturerDashboard extends StatelessWidget {
  const ManufacturerDashboard({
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
      appBar: AppBar(
        title: const Text('Dashboard'),
        actions: [
          IconButton(
            icon: const Icon(Icons.inventory_2_outlined),
            tooltip: 'My Products',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ManageProductsScreen()),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const CreateShipmentScreen()),
        ),
        icon: const Icon(Icons.add),
        label: const Text('Create Shipment'),
        backgroundColor: AppColors.primaryBlue,
      ),
      body: StreamBuilder<List<ShipmentModel>>(
        stream: shipmentsStream,
        builder: (context, snapshot) {
          final shipments = snapshot.data ?? [];
          final total = shipments.length;
          final pending = shipments.where((s) => s.status == ShipmentStatus.created).length;
          final inTransit = shipments
              .where((s) => [
                ShipmentStatus.shipped,
                ShipmentStatus.receivedAtHub,
                ShipmentStatus.hubVerified,
                ShipmentStatus.outForDelivery,
              ].contains(s.status))
              .length;
          final completed = shipments.where((s) => s.status == ShipmentStatus.completed).length;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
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
                  StatCard(label: 'Total Shipments', value: total, color: AppColors.primaryBlue),
                  StatCard(label: 'Pending', value: pending, color: AppColors.warning),
                  StatCard(label: 'In Transit', value: inTransit, color: AppColors.primaryBlue),
                  StatCard(label: 'Completed', value: completed, color: AppColors.success),
                ],
              ),
              const SizedBox(height: 12),
              StreamBuilder<List<IssueModel>>(
                stream: issuesStream,
                builder: (context, issueSnapshot) {
                  final issueCount = issueSnapshot.data?.length ?? 0;
                  return StatCard(label: 'Issues', value: issueCount, color: AppColors.error, wide: true);
                },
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
              const Text('Recent Shipments', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              const SizedBox(height: 12),
              if (shipments.isEmpty)
                const Text('No shipments yet. Tap "Create Shipment" to get started.',
                    style: TextStyle(color: Colors.black54))
              else
                for (final s in shipments.take(5))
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
