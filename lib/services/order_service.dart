import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/order_model.dart';

/// Firestore reads for orders. All writes happen exclusively through the
/// placeOrder Cloud Function (see BlockchainService.placeOrder) since order
/// creation also creates a blockchain shipment — same pattern as shipments
/// themselves.
class OrderService {
  OrderService({FirebaseFirestore? firestore}) : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _ordersRef => _firestore.collection('orders');

  Stream<List<OrderModel>> streamForCustomer(String customerId) => _ordersRef
      .where('customerId', isEqualTo: customerId)
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((s) => s.docs.map(OrderModel.fromFirestore).toList());

  Stream<List<OrderModel>> streamForManufacturer(String manufacturerId) => _ordersRef
      .where('manufacturerId', isEqualTo: manufacturerId)
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((s) => s.docs.map(OrderModel.fromFirestore).toList());

  Stream<OrderModel?> streamOrder(String orderId) =>
      _ordersRef.doc(orderId).snapshots().map((doc) => doc.exists ? OrderModel.fromFirestore(doc) : null);
}
