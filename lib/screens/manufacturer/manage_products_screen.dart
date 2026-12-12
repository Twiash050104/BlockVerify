import 'package:flutter/material.dart';

import '../../models/product_model.dart';
import '../../services/auth_service.dart';
import '../../services/product_service.dart';
import '../../theme/app_theme.dart';
import 'create_product_screen.dart';

/// Manufacturer's product catalog management — reachable from the
/// Dashboard rather than a new bottom-nav tab, keeping the existing
/// 4-tab navigation unchanged (brief: "keep navigation simple").
class ManageProductsScreen extends StatelessWidget {
  const ManageProductsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final authService = AuthService();
    final productService = ProductService();
    final uid = authService.currentUser!.uid;

    return Scaffold(
      appBar: AppBar(title: const Text('My Products')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const CreateProductScreen()),
        ),
        icon: const Icon(Icons.add),
        label: const Text('Add Product'),
        backgroundColor: AppColors.primaryBlue,
      ),
      body: StreamBuilder<List<ProductModel>>(
        stream: productService.streamForManufacturer(uid),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final products = snapshot.data ?? [];
          if (products.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.inventory_2_outlined, size: 48, color: Colors.black26),
                    const SizedBox(height: 12),
                    const Text(
                      'No products yet. Tap "Add Product" to list one for customers to buy.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.black54),
                    ),
                  ],
                ),
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              for (final product in products)
                Card(
                  key: ValueKey(product.productId),
                  margin: const EdgeInsets.only(bottom: 12),
                  child: ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: Color(0xFFE3EDFB),
                      child: Icon(Icons.inventory_2_outlined, color: AppColors.primaryBlue),
                    ),
                    title: Text(product.name),
                    subtitle: Text('₹${product.price.toStringAsFixed(0)} · ${product.stock} in stock'),
                    trailing: IconButton(
                      icon: const Icon(Icons.edit_outlined),
                      tooltip: 'Edit stock',
                      onPressed: () => _editStock(context, productService, product),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _editStock(BuildContext context, ProductService service, ProductModel product) async {
    final controller = TextEditingController(text: product.stock.toString());
    final newStock = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Update Stock — ${product.name}'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Stock Quantity'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(int.tryParse(controller.text.trim())),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (newStock == null || newStock < 0) return;
    await service.updateStock(product.productId, newStock);
  }
}
