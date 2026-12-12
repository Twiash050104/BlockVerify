import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/enums.dart';
import '../models/shipment_model.dart';
import '../theme/app_theme.dart';

class ShipmentCard extends StatelessWidget {
  const ShipmentCard({super.key, required this.shipment, required this.onTap});

  final ShipmentModel shipment;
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
                    child: Text(
                      shipment.shipmentId,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                  ),
                  if (shipment.hasOpenIssue)
                    const Padding(
                      padding: EdgeInsets.only(left: 8),
                      child: Icon(Icons.warning_amber_rounded, color: AppColors.warning, size: 18),
                    ),
                  _StatusChip(status: shipment.status),
                ],
              ),
              const SizedBox(height: 6),
              Text(shipment.productName, style: const TextStyle(fontSize: 14)),
              const SizedBox(height: 4),
              Text(
                'Qty ${shipment.quantity} · ${DateFormat.yMMMd().format(shipment.createdAt)}',
                style: const TextStyle(fontSize: 12, color: Colors.black54),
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

  final ShipmentStatus status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      ShipmentStatus.completed => AppColors.success,
      ShipmentStatus.created => AppColors.warning,
      _ => AppColors.primaryBlue,
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status.displayLabel,
        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600),
      ),
    );
  }
}
