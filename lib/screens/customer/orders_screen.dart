import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/order_model.dart';
import '../../theme/app_theme.dart';
import 'order_details_screen.dart';

/// Customer's "Orders" tab — the e-commerce order list (brief section 6),
/// each card linking into OrderDetailsScreen, which connects the purchase
/// to its physical shipment.
class OrdersScreen extends StatelessWidget {
  const OrdersScreen({super.key, required this.orders});

  final Stream<List<OrderModel>> orders;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My Orders')),
      body: StreamBuilder<List<OrderModel>>(
        stream: orders,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final list = snapshot.data ?? [];
          if (list.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.receipt_long_outlined, size: 48, color: Colors.black26),
                    SizedBox(height: 12),
                    Text('No orders yet.', style: TextStyle(color: Colors.black54)),
                  ],
                ),
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final order in list)
                Card(
                  key: ValueKey(order.orderId),
                  margin: const EdgeInsets.only(bottom: 12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => OrderDetailsScreen(orderId: order.orderId)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(order.orderId, style: const TextStyle(fontWeight: FontWeight.w700)),
                              ),
                              Text(
                                '₹${order.total.toStringAsFixed(0)}',
                                style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primaryBlue),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text('${order.productName} · Qty ${order.quantity}'),
                          const SizedBox(height: 4),
                          Text(
                            '${DateFormat.yMMMd().format(order.createdAt)} · Shipment ${order.shipmentId}',
                            style: const TextStyle(fontSize: 12, color: Colors.black54),
                          ),
                        ],
                      ),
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
