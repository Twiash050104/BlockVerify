import 'package:cloud_firestore/cloud_firestore.dart';

/// Firestore: orders/{orderId}  (orderId e.g. "ORD-2026-000123")
///
/// Deliberately carries no separately-synced status field — the order's
/// displayed status is always derived live from its linked shipment
/// (shipmentId), so it can never drift out of sync with the real,
/// blockchain-backed supply-chain state. See ARCHITECTURE.md's e-commerce
/// integration notes for why.
class OrderModel {
  final String orderId;
  final String customerId;
  final String customerName;
  final String productId;
  final String productName;
  final String? productImageUrl;
  final int quantity;
  final double unitPrice;
  final double deliveryFee;
  final double total;

  /// The shipment created to fulfill this order — always present, since
  /// placeOrder() creates the order and its shipment together.
  final String shipmentId;

  final String manufacturerId;
  final String hubId;
  final DateTime createdAt;

  const OrderModel({
    required this.orderId,
    required this.customerId,
    required this.customerName,
    required this.productId,
    required this.productName,
    this.productImageUrl,
    required this.quantity,
    required this.unitPrice,
    required this.deliveryFee,
    required this.total,
    required this.shipmentId,
    required this.manufacturerId,
    required this.hubId,
    required this.createdAt,
  });

  factory OrderModel.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data()!;
    return OrderModel(
      orderId: doc.id,
      customerId: data['customerId'] as String,
      customerName: data['customerName'] as String,
      productId: data['productId'] as String,
      productName: data['productName'] as String,
      productImageUrl: data['productImageUrl'] as String?,
      quantity: (data['quantity'] as num).toInt(),
      unitPrice: (data['unitPrice'] as num).toDouble(),
      deliveryFee: (data['deliveryFee'] as num).toDouble(),
      total: (data['total'] as num).toDouble(),
      shipmentId: data['shipmentId'] as String,
      manufacturerId: data['manufacturerId'] as String,
      hubId: data['hubId'] as String,
      createdAt: (data['createdAt'] as Timestamp).toDate(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'customerId': customerId,
      'customerName': customerName,
      'productId': productId,
      'productName': productName,
      'productImageUrl': productImageUrl,
      'quantity': quantity,
      'unitPrice': unitPrice,
      'deliveryFee': deliveryFee,
      'total': total,
      'shipmentId': shipmentId,
      'manufacturerId': manufacturerId,
      'hubId': hubId,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }
}
