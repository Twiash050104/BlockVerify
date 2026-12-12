import 'package:flutter/material.dart';

import '../../models/issue_model.dart';
import '../../models/order_model.dart';
import '../../models/user_model.dart';
import '../../services/issue_service.dart';
import '../../services/order_service.dart';
import '../shared/issues_list_screen.dart';
import '../shared/profile_screen.dart';
import 'orders_screen.dart';
import 'product_browse_screen.dart';

/// Customer bottom navigation shell (brief section 4):
/// Home, Orders, Issues, Profile.
class CustomerHome extends StatefulWidget {
  const CustomerHome({super.key, required this.profile});

  final UserModel profile;

  @override
  State<CustomerHome> createState() => _CustomerHomeState();
}

class _CustomerHomeState extends State<CustomerHome> {
  int _index = 0;

  // Created exactly once per shell lifetime, not inline in build() — see
  // manufacturer_dashboard.dart's doc comment for why that matters.
  late final Stream<List<OrderModel>> _ordersStream =
      OrderService().streamForCustomer(widget.profile.uid);
  late final Stream<List<IssueModel>> _issuesStream =
      IssueService().streamForCustomer(widget.profile.uid);

  @override
  Widget build(BuildContext context) {
    final pages = [
      const ProductBrowseScreen(),
      OrdersScreen(orders: _ordersStream),
      IssuesListScreen(
        title: 'Issues',
        issues: _issuesStream,
      ),
      ProfileScreen(profile: widget.profile),
    ];

    return Scaffold(
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'Orders'),
          NavigationDestination(icon: Icon(Icons.flag_outlined), selectedIcon: Icon(Icons.flag), label: 'Issues'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profile'),
        ],
      ),
    );
  }
}
