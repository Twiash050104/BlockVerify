import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../models/enums.dart';
import '../../models/user_model.dart';
import '../../services/auth_service.dart';
import '../../services/blockchain_service.dart';
import '../../utils/shipment_id_generator.dart';
import '../shared/shipment_details_screen.dart';

/// Manufacturer's Create Shipment form (brief section 9). Generates a
/// unique BV-YYYY-###### ID, then hands off to the Cloud Functions relayer
/// to write the Firestore doc and the on-chain createShipment() call
/// together (see ARCHITECTURE.md section 5 — shipments are Cloud
/// Functions-only writes).
class CreateShipmentScreen extends StatefulWidget {
  const CreateShipmentScreen({super.key});

  @override
  State<CreateShipmentScreen> createState() => _CreateShipmentScreenState();
}

class _CreateShipmentScreenState extends State<CreateShipmentScreen> {
  final _formKey = GlobalKey<FormState>();
  final _authService = AuthService();
  final _blockchainService = BlockchainService();

  final _productNameController = TextEditingController();
  final _productDescriptionController = TextEditingController();
  final _quantityController = TextEditingController(text: '1');
  final _orderReferenceController = TextEditingController();
  final _destinationHubController = TextEditingController();

  List<UserModel> _hubs = [];
  List<UserModel> _customers = [];
  UserModel? _selectedHub;
  UserModel? _selectedCustomer;
  bool _isLoadingUsers = true;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  Future<void> _loadUsers() async {
    final hubs = await _authService.listUsersByRole(UserRole.hub);
    final customers = await _authService.listUsersByRole(UserRole.customer);
    if (!mounted) return;
    setState(() {
      _hubs = hubs;
      _customers = customers;
      _isLoadingUsers = false;
    });
  }

  @override
  void dispose() {
    _productNameController.dispose();
    _productDescriptionController.dispose();
    _quantityController.dispose();
    _orderReferenceController.dispose();
    _destinationHubController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedHub == null || _selectedCustomer == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a hub and a customer.')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final shipmentId = await ShipmentIdGenerator(FirebaseFirestore.instance).generate();

      await _blockchainService.createShipment(
        shipmentId: shipmentId,
        productName: _productNameController.text.trim(),
        productDescription: _productDescriptionController.text.trim(),
        quantity: int.parse(_quantityController.text.trim()),
        orderReference: _orderReferenceController.text.trim(),
        hubId: _selectedHub!.uid,
        customerId: _selectedCustomer!.uid,
        destinationHub: _destinationHubController.text.trim(),
      );

      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => ShipmentDetailsScreen(shipmentId: shipmentId)),
      );
    } on BlockchainException catch (e) {
      _showError(e.message);
    } catch (_) {
      _showError('Could not create the shipment. Please try again.');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create Shipment')),
      body: _isLoadingUsers
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    TextFormField(
                      controller: _productNameController,
                      decoration: const InputDecoration(labelText: 'Product Name'),
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _productDescriptionController,
                      maxLines: 2,
                      decoration: const InputDecoration(labelText: 'Product Description'),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _quantityController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Quantity'),
                      validator: (v) {
                        final n = int.tryParse(v?.trim() ?? '');
                        if (n == null || n <= 0) return 'Enter a valid quantity';
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _orderReferenceController,
                      decoration: const InputDecoration(labelText: 'Order Reference'),
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<UserModel>(
                      initialValue: _selectedCustomer,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Customer'),
                      items: [
                        for (final c in _customers)
                          DropdownMenuItem(
                            value: c,
                            child: Text(
                              '${c.name} (${c.email})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => setState(() => _selectedCustomer = v),
                      validator: (v) => v == null ? 'Select a customer' : null,
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<UserModel>(
                      initialValue: _selectedHub,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Hub'),
                      items: [
                        for (final h in _hubs)
                          DropdownMenuItem(
                            value: h,
                            child: Text(
                              '${h.name} (${h.email})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => setState(() => _selectedHub = v),
                      validator: (v) => v == null ? 'Select a hub' : null,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _destinationHubController,
                      decoration: const InputDecoration(labelText: 'Destination Hub (location)'),
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton(
                      onPressed: _isSubmitting ? null : _submit,
                      child: _isSubmitting
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Text('Create Shipment'),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
