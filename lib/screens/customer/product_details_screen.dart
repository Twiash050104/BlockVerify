import 'package:flutter/material.dart';

import '../../models/product_model.dart';
import '../../services/cart_service.dart';
import '../../services/product_service.dart';
import '../../theme/app_theme.dart';
import 'cart_screen.dart';

class ProductDetailsScreen extends StatefulWidget {
  const ProductDetailsScreen({super.key, required this.productId});

  final String productId;

  @override
  State<ProductDetailsScreen> createState() => _ProductDetailsScreenState();
}

class _ProductDetailsScreenState extends State<ProductDetailsScreen> {
  final _productService = ProductService();
  late Future<ProductModel?> _future;
  int _quantity = 1;

  @override
  void initState() {
    super.initState();
    _future = _productService.getProduct(widget.productId);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Product')),
      body: FutureBuilder<ProductModel?>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final product = snapshot.data;
          if (product == null) {
            return const Center(child: Text('Product not found.'));
          }

          return SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      AspectRatio(
                        aspectRatio: 1.3,
                        child: Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0F1F3),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Center(
                            child: Icon(Icons.inventory_2_outlined, size: 64, color: Colors.black26),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(product.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text(product.category, style: const TextStyle(color: Colors.black54)),
                      const SizedBox(height: 8),
                      Text(
                        '₹${product.price.toStringAsFixed(0)}',
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.primaryBlue),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        product.stock > 0 ? '${product.stock} in stock' : 'Out of stock',
                        style: TextStyle(color: product.stock > 0 ? AppColors.success : AppColors.error, fontSize: 13),
                      ),
                      const Divider(height: 32),
                      const Text('Description', style: TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      Text(product.description),
                      const Divider(height: 32),
                      _InfoRow(label: 'Manufacturer', value: product.manufacturerName),
                      if (product.stock > 0) ...[
                        const SizedBox(height: 20),
                        Row(
                          children: [
                            const Text('Quantity', style: TextStyle(fontWeight: FontWeight.w600)),
                            const Spacer(),
                            IconButton(
                              icon: const Icon(Icons.remove_circle_outline),
                              onPressed: _quantity > 1 ? () => setState(() => _quantity--) : null,
                            ),
                            Text('$_quantity', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                            IconButton(
                              icon: const Icon(Icons.add_circle_outline),
                              onPressed: _quantity < product.stock ? () => setState(() => _quantity++) : null,
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: ElevatedButton.icon(
                      onPressed: product.stock <= 0
                          ? null
                          : () {
                              CartService.instance.add(product, quantity: _quantity);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('${product.name} added to cart'),
                                  action: SnackBarAction(
                                    label: 'View Cart',
                                    onPressed: () => Navigator.of(context).push(
                                      MaterialPageRoute(builder: (_) => const CartScreen()),
                                    ),
                                  ),
                                ),
                              );
                            },
                      icon: const Icon(Icons.add_shopping_cart),
                      label: Text(product.stock > 0 ? 'Add to Cart' : 'Out of Stock'),
                    ),
                  ),
                ),
              ],
            ),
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
    return Row(
      children: [
        SizedBox(width: 120, child: Text(label, style: const TextStyle(color: Colors.black54, fontSize: 13))),
        Expanded(child: Text(value, style: const TextStyle(fontSize: 13))),
      ],
    );
  }
}
