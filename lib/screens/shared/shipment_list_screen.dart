import 'package:flutter/material.dart';

import '../../models/shipment_model.dart';
import '../../widgets/shimmer.dart';
import '../../widgets/shipment_card.dart';
import 'scan_shipment_screen.dart';
import 'shipment_details_screen.dart';

/// Generic shipment list, reused for the Manufacturer/Hub "Shipments" tab
/// and the Customer "Orders" tab — the only difference between them is
/// which Firestore query feeds [shipments].
class ShipmentListScreen extends StatelessWidget {
  const ShipmentListScreen({
    super.key,
    required this.title,
    required this.shipments,
    this.emptyMessage = 'No shipments yet.',
  });

  final String title;
  final Stream<List<ShipmentModel>> shipments;
  final String emptyMessage;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          IconButton(
            icon: const Icon(Icons.qr_code_scanner),
            tooltip: 'Scan shipment QR',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ScanShipmentScreen()),
            ),
          ),
        ],
      ),
      body: StreamBuilder<List<ShipmentModel>>(
        stream: shipments,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const _ShipmentListSkeleton();
          }
          if (snapshot.hasError) {
            return Center(child: Text('Could not load shipments: ${snapshot.error}'));
          }
          final list = snapshot.data ?? [];
          if (list.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.local_shipping_outlined, size: 48, color: Colors.black26),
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
            // Built eagerly (not ListView.builder) — this list is small
            // (dozens of items, not thousands) and a StreamBuilder feeding
            // a lazy .builder list with fast-changing data (blockchain
            // confirmations updating Firestore in quick succession) can
            // trip a still-open Flutter framework bug in the lazy list's
            // element-reuse bookkeeping. Building eagerly sidesteps that
            // whole class of crash.
            children: [
              for (final shipment in list)
                ShipmentCard(
                  key: ValueKey(shipment.shipmentId),
                  shipment: shipment,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ShipmentDetailsScreen(shipmentId: shipment.shipmentId),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Mirrors ShipmentCard's layout so the loading state doesn't visually
/// "jump" once real data arrives — shown instead of a bare spinner while
/// the shipments stream's first snapshot is still in flight.
class _ShipmentListSkeleton extends StatelessWidget {
  const _ShipmentListSkeleton();

  @override
  Widget build(BuildContext context) {
    return Shimmer(
      child: ListView(
        padding: const EdgeInsets.all(16),
        physics: const NeverScrollableScrollPhysics(),
        children: List.generate(4, (_) => const _ShipmentCardSkeleton()),
      ),
    );
  }
}

class _ShipmentCardSkeleton extends StatelessWidget {
  const _ShipmentCardSkeleton();

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const ShimmerBox(width: 120, height: 15),
                const Spacer(),
                ShimmerBox(width: 70, height: 20, borderRadius: 20),
              ],
            ),
            const SizedBox(height: 10),
            const ShimmerBox(width: 160, height: 14),
            const SizedBox(height: 8),
            const ShimmerBox(width: 100, height: 12),
          ],
        ),
      ),
    );
  }
}
