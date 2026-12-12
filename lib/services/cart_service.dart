import 'package:flutter/foundation.dart';

import '../models/product_model.dart';

class CartItem {
  CartItem({required this.product, required this.quantity});

  final ProductModel product;
  int quantity;

  double get subtotal => product.price * quantity;
}

/// The shopping cart is deliberately kept as simple, ephemeral in-memory
/// state (a ChangeNotifier singleton, no new state-management package) —
/// not a Firestore collection. Persisting an abandoned cart across app
/// sessions has no real value for this academic prototype, and would be
/// unnecessary complexity (brief constraint: keep it simple).
///
/// UI listens via ListenableBuilder(listenable: CartService.instance, ...).
class CartService extends ChangeNotifier {
  CartService._();

  static final CartService instance = CartService._();

  final Map<String, CartItem> _items = {};

  List<CartItem> get items => _items.values.toList(growable: false);

  int get itemCount => _items.values.fold(0, (sum, item) => sum + item.quantity);

  double get subtotal => _items.values.fold(0.0, (sum, item) => sum + item.subtotal);

  /// Flat simulated delivery fee — this is an academic prototype, not a
  /// real logistics-pricing engine (brief: keep payment simple, no crypto
  /// payments, simulated checkout only).
  double get deliveryFee => _items.isEmpty ? 0 : 49.0;

  double get total => subtotal + deliveryFee;

  void add(ProductModel product, {int quantity = 1}) {
    final existing = _items[product.productId];
    if (existing != null) {
      existing.quantity += quantity;
    } else {
      _items[product.productId] = CartItem(product: product, quantity: quantity);
    }
    notifyListeners();
  }

  void updateQuantity(String productId, int quantity) {
    if (quantity <= 0) {
      _items.remove(productId);
    } else {
      _items[productId]?.quantity = quantity;
    }
    notifyListeners();
  }

  void remove(String productId) {
    _items.remove(productId);
    notifyListeners();
  }

  void clear() {
    _items.clear();
    notifyListeners();
  }
}
