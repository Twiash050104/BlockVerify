import 'package:flutter/material.dart';

import '../../models/enums.dart';
import '../../models/shipment_model.dart';
import '../../models/user_model.dart';
import '../../theme/app_theme.dart';
import '../../widgets/recent_activity_feed.dart';
import '../../widgets/shipment_card.dart';
import '../../widgets/stat_card.dart';
import '../shared/shipment_details_screen.dart';

/// Customer's "Home" tab (brief section 18): Active Orders, Current
/// Shipments, Delivered — plus a quick list to jump into any order's full
/// supply-chain timeline.
///
/// [shipmentsStream] is owned and cached by CustomerHome (created once, not
/// per-rebuild) — see manufacturer_dashboard.dart's doc comment for why.
class CustomerDashboard extends StatelessWidget {
  const CustomerDashboard({super.key, required this.profile, required this.shipmentsStream});

  final UserModel profile;
  final Stream<List<ShipmentModel>> shipmentsStream;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('BlockVerify')),
      body: StreamBuilder<List<ShipmentModel>>(
        stream: shipmentsStream,
        builder: (context, snapshot) {
          final shipments = snapshot.data ?? [];
          final active = shipments.where((s) => s.status != ShipmentStatus.completed).length;
          final delivered = shipments.where((s) => s.status == ShipmentStatus.completed).length;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              Text('Welcome, ${profile.name}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(child: StatCard(label: 'Active Orders', value: active, color: AppColors.primaryBlue)),
                  const SizedBox(width: 12),
                  Expanded(child: StatCard(label: 'Delivered', value: delivered, color: AppColors.success)),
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
              const Text('Your Orders', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              const SizedBox(height: 12),
              if (shipments.isEmpty)
                const Text('No orders yet.', style: TextStyle(color: Colors.black54))
              else
                for (final s in shipments)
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
