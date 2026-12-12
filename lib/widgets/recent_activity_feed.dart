import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/enums.dart';
import '../models/shipment_event_model.dart';
import '../models/shipment_model.dart';
import '../services/shipment_service.dart';
import '../theme/app_theme.dart';

/// A merged, most-recent-first feed of blockchain-confirmed events across
/// the given shipments — built purely client-side from data the dashboard
/// already streams, so it adds visible, live "this app is really talking
/// to a blockchain" content without any backend/schema changes.
class RecentActivityFeed extends StatefulWidget {
  const RecentActivityFeed({super.key, required this.shipments, this.maxItems = 8});

  final List<ShipmentModel> shipments;
  final int maxItems;

  @override
  State<RecentActivityFeed> createState() => _RecentActivityFeedState();
}

class _RecentActivityFeedState extends State<RecentActivityFeed> {
  final _shipmentService = ShipmentService();
  late Future<List<_ActivityItem>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void didUpdateWidget(covariant RecentActivityFeed oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldIds = oldWidget.shipments.map((s) => s.shipmentId).toSet();
    final newIds = widget.shipments.map((s) => s.shipmentId).toSet();
    if (!oldIds.containsAll(newIds) || !newIds.containsAll(oldIds)) {
      setState(() {
        _future = _load();
      });
    }
  }

  Future<List<_ActivityItem>> _load() async {
    // Cap how many shipments we fan out to — plenty for a college-scale
    // dataset, avoids unbounded reads as the demo data grows.
    final recentShipments = widget.shipments.take(10).toList();

    final results = await Future.wait(
      recentShipments.map((s) async {
        final events = await _shipmentService.streamEvents(s.shipmentId).first;
        return events
            .where((e) => e.txStatus == TxStatus.confirmed)
            .map((e) => _ActivityItem(shipment: s, event: e));
      }),
    );

    final merged = results.expand((e) => e).toList()..sort((a, b) => b.event.timestamp.compareTo(a.event.timestamp));

    return merged.take(widget.maxItems).toList();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<_ActivityItem>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          );
        }
        final items = snapshot.data ?? [];
        if (items.isEmpty) {
          return const Text(
            'Blockchain-confirmed activity will appear here once a shipment is verified or updated.',
            style: TextStyle(fontSize: 12, color: Colors.black54),
          );
        }
        return Column(
          children: [
            for (final item in items)
              _ActivityRow(key: ValueKey('${item.shipment.shipmentId}_${item.event.eventId}'), item: item),
          ],
        );
      },
    );
  }
}

class _ActivityItem {
  const _ActivityItem({required this.shipment, required this.event});
  final ShipmentModel shipment;
  final ShipmentEventModel event;
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({super.key, required this.item});

  final _ActivityItem item;

  @override
  Widget build(BuildContext context) {
    final event = item.event;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(Icons.bolt, size: 16, color: AppColors.primaryBlue),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: _describeEvent(event.eventType),
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                      TextSpan(
                        text: ' · ${item.shipment.shipmentId}',
                        style: const TextStyle(fontSize: 13, color: Colors.black54),
                      ),
                    ],
                  ),
                ),
                Text(
                  '${event.actorName} · ${DateFormat.yMMMd().add_jm().format(event.timestamp)}',
                  style: const TextStyle(fontSize: 11, color: Colors.black45),
                ),
              ],
            ),
          ),
          if (event.blockExplorerUrl != null)
            IconButton(
              icon: const Icon(Icons.open_in_new, size: 15, color: AppColors.primaryBlue),
              tooltip: 'View on Etherscan',
              visualDensity: VisualDensity.compact,
              onPressed: () => launchUrl(
                Uri.parse(event.blockExplorerUrl!),
                mode: LaunchMode.externalApplication,
              ),
            ),
        ],
      ),
    );
  }

  String _describeEvent(EventType type) {
    switch (type) {
      case EventType.orderCreated:
        return 'Order created';
      case EventType.manufacturerVerified:
        return 'Manufacturer verified';
      case EventType.shipped:
        return 'Shipped';
      case EventType.hubReceived:
        return 'Received at hub';
      case EventType.hubVerified:
        return 'Verified by hub';
      case EventType.delivered:
        return 'Delivered';
      case EventType.customerConfirmed:
        return 'Customer confirmed';
      case EventType.issueReported:
        return 'Issue reported';
      case EventType.issueUnderReview:
        return 'Issue under review';
      case EventType.issueResolved:
        return 'Issue resolved';
    }
  }
}
