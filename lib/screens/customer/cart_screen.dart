import 'package:flutter/material.dart';

import '../../services/blockchain_service.dart';
import '../../services/cart_service.dart';
import '../../theme/app_theme.dart';
import 'order_details_screen.dart';

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  final _blockchainService = BlockchainService();
  bool _isPlacingOrder = false;

  Future<void> _checkout() async {
    final cart = CartService.instance;
    if (cart.items.isEmpty) return;

    setState(() => _isPlacingOrder = true);
    try {
      // Simulated checkout (brief section 3: no cryptocurrency payments,
      // a simple "Place Order" that succeeds is enough for the prototype).
      // Orders placed one product at a time — each cart line becomes its
      // own order/shipment, since a shipment in this system always tracks
      // exactly one product line through the supply chain.
      String? firstOrderId;
      for (final item in cart.items) {
        final result = await _blockchainService.placeOrder(
          productId: item.product.productId,
          quantity: item.quantity,
        );
        firstOrderId ??= result.orderId;
      }

      cart.clear();

      if (!mounted) return;
      if (firstOrderId != null) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => OrderDetailsScreen(orderId: firstOrderId!)),
        );
      }
    } on BlockchainException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _isPlacingOrder = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cart')),
      body: ListenableBuilder(
        listenable: CartService.instance,
        builder: (context, _) {
          final cart = CartService.instance;
          if (cart.items.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.shopping_cart_outlined, size: 48, color: Colors.black26),
                    SizedBox(height: 12),
                    Text('Your cart is empty.', style: TextStyle(color: Colors.black54)),
                  ],
                ),
              ),
            );
          }

          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    for (final item in cart.items)
                      Card(
                        key: ValueKey(item.product.productId),
                        margin: const EdgeInsets.only(bottom: 12),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF0F1F3),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(Icons.inventory_2_outlined, color: Colors.black26),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(item.product.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                                    Text(
                                      '₹${item.product.price.toStringAsFixed(0)} each',
                                      style: const TextStyle(fontSize: 12, color: Colors.black54),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.remove_circle_outline, size: 20),
                                onPressed: () =>
                                    cart.updateQuantity(item.product.productId, item.quantity - 1),
                              ),
                              Text('${item.quantity}'),
                              IconButton(
                                icon: const Icon(Icons.add_circle_outline, size: 20),
                                onPressed: item.quantity < item.product.stock
                                    ? () => cart.updateQuantity(item.product.productId, item.quantity + 1)
                                    : null,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              SafeArea(
                top: false,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(top: BorderSide(color: Color(0xFFEAEAEA))),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _totalsRow('Subtotal', cart.subtotal),
                      _totalsRow('Delivery', cart.deliveryFee),
                      const Divider(),
                      _totalsRow('Total', cart.total, bold: true),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: _isPlacingOrder ? null : _checkout,
                        child: _isPlacingOrder
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Text('Place Order'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _totalsRow(String label, double amount, {bool bold = false}) {
    final style = TextStyle(
      fontWeight: bold ? FontWeight.w800 : FontWeight.w400,
      fontSize: bold ? 16 : 14,
      color: bold ? AppColors.primaryBlue : Colors.black87,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: style),
          Text('₹${amount.toStringAsFixed(0)}', style: style),
        ],
      ),
    );
  }
}
