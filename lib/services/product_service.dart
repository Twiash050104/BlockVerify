import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/product_model.dart';

/// Products carry no blockchain involvement — they're the e-commerce
/// catalog, not part of the verification/audit trail — so unlike shipments
/// they're written directly by the client rather than through a Cloud
/// Function. Firestore rules restrict writes to the owning manufacturer.
class ProductService {
  ProductService({FirebaseFirestore? firestore}) : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _productsRef => _firestore.collection('products');

  Stream<List<ProductModel>> streamAllProducts() => _productsRef
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((s) => s.docs.map(ProductModel.fromFirestore).toList());

  Stream<List<ProductModel>> streamForManufacturer(String manufacturerId) => _productsRef
      .where('manufacturerId', isEqualTo: manufacturerId)
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((s) => s.docs.map(ProductModel.fromFirestore).toList());

  Future<ProductModel?> getProduct(String productId) async {
    final doc = await _productsRef.doc(productId).get();
    return doc.exists ? ProductModel.fromFirestore(doc) : null;
  }

  Future<void> createProduct({
    required String name,
    required String description,
    required double price,
    required String category,
    String? imageUrl,
    required String manufacturerId,
    required String manufacturerName,
    required int stock,
  }) {
    return _productsRef.add({
      'name': name,
      'description': description,
      'price': price,
      'category': category,
      'imageUrl': imageUrl,
      'manufacturerId': manufacturerId,
      'manufacturerName': manufacturerName,
      'stock': stock,
      'createdAt': Timestamp.now(),
    });
  }

  Future<void> updateStock(String productId, int newStock) =>
      _productsRef.doc(productId).update({'stock': newStock});

  Future<void> updateProduct(
    String productId, {
    required String name,
    required String description,
    required double price,
    required String category,
    required int stock,
  }) {
    return _productsRef.doc(productId).update({
      'name': name,
      'description': description,
      'price': price,
      'category': category,
      'stock': stock,
    });
  }
}
