import 'package:cloud_firestore/cloud_firestore.dart';

import 'enums.dart';

/// Firestore: shipments/{shipmentId}
///
/// shipmentId itself (e.g. "BV-2026-000123") is used as the document ID.
class ShipmentModel {
  final String shipmentId;
  final String productName;
  final String productDescription;
  final int quantity;
  final String orderReference;

  final String manufacturerId;
  final String manufacturerName;

  final String hubId;
  final String hubName;
  final String destinationHub;

  final String customerId;
  final String customerName;

  final ShipmentStatus status;
  final bool hasOpenIssue;

  /// keccak256(shipmentId) as a 0x-prefixed hex string, used as the key on
  /// the smart contract. Computed once at creation time.
  final String onChainId;

  final DateTime createdAt;
  final DateTime updatedAt;

  const ShipmentModel({
    required this.shipmentId,
    required this.productName,
    required this.productDescription,
    required this.quantity,
    required this.orderReference,
    required this.manufacturerId,
    required this.manufacturerName,
    required this.hubId,
    required this.hubName,
    required this.destinationHub,
    required this.customerId,
    required this.customerName,
    required this.status,
    required this.hasOpenIssue,
    required this.onChainId,
    required this.createdAt,
    required this.updatedAt,
  });

  factory ShipmentModel.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data()!;
    return ShipmentModel(
      shipmentId: doc.id,
      productName: data['productName'] as String,
      productDescription: data['productDescription'] as String,
      quantity: data['quantity'] as int,
      orderReference: data['orderReference'] as String,
      manufacturerId: data['manufacturerId'] as String,
      manufacturerName: data['manufacturerName'] as String,
      hubId: data['hubId'] as String,
      hubName: data['hubName'] as String,
      destinationHub: data['destinationHub'] as String,
      customerId: data['customerId'] as String,
      customerName: data['customerName'] as String,
      status: ShipmentStatusX.fromStorage(data['status'] as String),
      hasOpenIssue: data['hasOpenIssue'] as bool? ?? false,
      onChainId: data['onChainId'] as String,
      createdAt: (data['createdAt'] as Timestamp).toDate(),
      updatedAt: (data['updatedAt'] as Timestamp).toDate(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'productName': productName,
      'productDescription': productDescription,
      'quantity': quantity,
      'orderReference': orderReference,
      'manufacturerId': manufacturerId,
      'manufacturerName': manufacturerName,
      'hubId': hubId,
      'hubName': hubName,
      'destinationHub': destinationHub,
      'customerId': customerId,
      'customerName': customerName,
      'status': status.storageValue,
      'hasOpenIssue': hasOpenIssue,
      'onChainId': onChainId,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }
}
