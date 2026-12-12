import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/order_model.dart';
import '../../models/shipment_event_model.dart';
import '../../models/shipment_model.dart';
import '../../services/order_service.dart';
import '../../services/shipment_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/status_timeline.dart';
import '../shared/shipment_details_screen.dart';

/// Connects "I bought this product" to "here's exactly what happened to
/// the physical shipment" (the core integration goal) — the order summary
/// plus the existing StatusTimeline, both driven off the same shipment.
/// All actions (Confirm Delivery, Report Issue, evidence, QR, verification
/// record) stay on the existing ShipmentDetailsScreen rather than being
/// duplicated here — this screen is a connector, not a second action
/// surface.
class OrderDetailsScreen extends StatefulWidget {
  const OrderDetailsScreen({super.key, required this.orderId});

  final String orderId;

  @override
  State<OrderDetailsScreen> createState() => _OrderDetailsScreenState();
}

class _OrderDetailsScreenState extends State<OrderDetailsScreen> {
  final _orderService = OrderService();
  final _shipmentService = ShipmentService();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.orderId)),
      body: StreamBuilder<OrderModel?>(
        stream: _orderService.streamOrder(widget.orderId),
        builder: (context, orderSnapshot) {
          if (orderSnapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final order = orderSnapshot.data;
          if (order == null) {
            return const Center(child: Text('Order not found.'));
          }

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
                          Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: const Color(0xFFF0F1F3),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(Icons.inventory_2_outlined, color: Colors.black26),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(order.productName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                                Text('Qty ${order.quantity}', style: const TextStyle(color: Colors.black54, fontSize: 13)),
                              ],
                            ),
                          ),
                          Text(
                            '₹${order.total.toStringAsFixed(0)}',
                            style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primaryBlue),
                          ),
                        ],
                      ),
                      const Divider(height: 24),
                      _InfoRow(label: 'Order ID', value: order.orderId),
                      _InfoRow(label: 'Shipment ID', value: order.shipmentId),
                      _InfoRow(label: 'Ordered', value: DateFormat.yMMMd().add_jm().format(order.createdAt)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => ShipmentDetailsScreen(shipmentId: order.shipmentId)),
                ),
                icon: const Icon(Icons.local_shipping_outlined),
                label: const Text('View Full Shipment Details'),
              ),
              const SizedBox(height: 24),
              const Text('Supply Chain Timeline', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              const SizedBox(height: 12),
              StreamBuilder<ShipmentModel?>(
                stream: _shipmentService.streamShipment(order.shipmentId),
                builder: (context, shipmentSnapshot) {
                  final shipment = shipmentSnapshot.data;
                  if (shipment == null) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  return StreamBuilder<List<ShipmentEventModel>>(
                    stream: _shipmentService.streamEvents(order.shipmentId),
                    builder: (context, eventsSnapshot) {
                      final events = eventsSnapshot.data ?? [];
                      return StatusTimeline(currentStatus: shipment.status, events: events);
                    },
                  );
                },
              ),
            ],
          );
        },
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
        children: [
          SizedBox(width: 110, child: Text(label, style: const TextStyle(color: Colors.black54, fontSize: 13))),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }
}
