import 'package:flutter/material.dart';

import '../../models/issue_model.dart';
import '../../models/shipment_model.dart';
import '../../models/user_model.dart';
import '../../services/issue_service.dart';
import '../../services/shipment_service.dart';
import '../shared/issues_list_screen.dart';
import '../shared/profile_screen.dart';
import '../shared/shipment_list_screen.dart';
import 'manufacturer_dashboard.dart';

/// Manufacturer bottom navigation shell (brief section 4):
/// Dashboard, Shipments, Issues, Profile.
class ManufacturerHome extends StatefulWidget {
  const ManufacturerHome({super.key, required this.profile});

  final UserModel profile;

  @override
  State<ManufacturerHome> createState() => _ManufacturerHomeState();
}

class _ManufacturerHomeState extends State<ManufacturerHome> {
  int _index = 0;

  // Created exactly once per shell lifetime (late final field initializers
  // run on first access, then are cached) rather than inline in build() —
  // see manufacturer_dashboard.dart's doc comment for why that matters.
  late final Stream<List<ShipmentModel>> _shipmentsStream =
      ShipmentService().streamForManufacturer(widget.profile.uid);
  late final Stream<List<IssueModel>> _issuesStream =
      IssueService().streamForManufacturer(widget.profile.uid);

  @override
  Widget build(BuildContext context) {
    final pages = [
      ManufacturerDashboard(
        profile: widget.profile,
        shipmentsStream: _shipmentsStream,
        issuesStream: _issuesStream,
      ),
      ShipmentListScreen(
        title: 'Shipments',
        shipments: _shipmentsStream,
        emptyMessage: 'No shipments yet.',
      ),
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
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Dashboard'),
          NavigationDestination(icon: Icon(Icons.local_shipping_outlined), selectedIcon: Icon(Icons.local_shipping), label: 'Shipments'),
          NavigationDestination(icon: Icon(Icons.flag_outlined), selectedIcon: Icon(Icons.flag), label: 'Issues'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profile'),
        ],
      ),
    );
  }
}
