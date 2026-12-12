import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/block_explorer.dart';
import '../../models/enums.dart';
import '../../models/user_model.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.profile});

  final UserModel profile;

  @override
  Widget build(BuildContext context) {
    final authService = AuthService();

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const CircleAvatar(
              radius: 36,
              backgroundColor: Color(0xFFE3EDFB),
              child: Icon(Icons.person, size: 36, color: AppColors.primaryBlue),
            ),
            const SizedBox(height: 16),
            Center(
              child: Text(
                profile.name,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 4),
            Center(
              child: Text(profile.email, style: const TextStyle(color: Colors.black54)),
            ),
            const SizedBox(height: 8),
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primaryBlue.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  profile.role.displayLabel,
                  style: const TextStyle(color: AppColors.primaryBlue, fontWeight: FontWeight.w600, fontSize: 12),
                ),
              ),
            ),
            const SizedBox(height: 28),
            _BlockchainIdentityCard(role: profile.role),
            const SizedBox(height: 28),
            OutlinedButton.icon(
              onPressed: authService.logout,
              icon: const Icon(Icons.logout),
              label: const Text('Log Out'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows the blockchain wallet address that represents this role on-chain
/// (see ARCHITECTURE.md section 1 — one relayer wallet per role, not per
/// individual user). Makes the "you are represented on-chain" concept
/// concrete rather than abstract.
class _BlockchainIdentityCard extends StatelessWidget {
  const _BlockchainIdentityCard({required this.role});

  final UserRole role;

  @override
  Widget build(BuildContext context) {
    final address = BlockExplorer.relayerAddress[role];
    if (address == null) return const SizedBox.shrink();

    return Card(
      color: const Color(0xFFF3F7FE),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.link, size: 18, color: AppColors.primaryBlue),
                SizedBox(width: 8),
                Text('Blockchain Identity', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.primaryBlue)),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Actions you take are recorded on-chain under the ${role.displayLabel} wallet:',
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: SelectableText(
                    address,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.copy, size: 16),
                  tooltip: 'Copy address',
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: address));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Address copied')),
                    );
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.open_in_new, size: 16),
                  tooltip: 'View on Etherscan',
                  onPressed: () => launchUrl(
                    Uri.parse(BlockExplorer.addressUrl(address)),
                    mode: LaunchMode.externalApplication,
                  ),
                ),
              ],
            ),
            Text(
              'Network: ${BlockExplorer.networkName}',
              style: const TextStyle(fontSize: 11, color: Colors.black45),
            ),
          ],
        ),
      ),
    );
  }
}
