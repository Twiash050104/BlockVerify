import 'package:cloud_firestore/cloud_firestore.dart';

/// Firestore: products/{productId}
///
/// A product belongs to exactly one manufacturer (brief section 14 — no
/// marketplace/multi-seller complexity for this prototype). Placing an
/// order for this product creates a shipment assigned to [manufacturerId].
class ProductModel {
  final String productId;
  final String name;
  final String description;
  final double price;
  final String category;
  final String? imageUrl;
  final String manufacturerId;
  final String manufacturerName;
  final int stock;
  final DateTime createdAt;

  const ProductModel({
    required this.productId,
    required this.name,
    required this.description,
    required this.price,
    required this.category,
    this.imageUrl,
    required this.manufacturerId,
    required this.manufacturerName,
    required this.stock,
    required this.createdAt,
  });

  factory ProductModel.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data()!;
    return ProductModel(
      productId: doc.id,
      name: data['name'] as String,
      description: data['description'] as String,
      price: (data['price'] as num).toDouble(),
      category: data['category'] as String,
      imageUrl: data['imageUrl'] as String?,
      manufacturerId: data['manufacturerId'] as String,
      manufacturerName: data['manufacturerName'] as String,
      stock: (data['stock'] as num).toInt(),
      createdAt: (data['createdAt'] as Timestamp).toDate(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'description': description,
      'price': price,
      'category': category,
      'imageUrl': imageUrl,
      'manufacturerId': manufacturerId,
      'manufacturerName': manufacturerName,
      'stock': stock,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }
}
