import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Shown while the app checks whether a Firebase session already exists.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.verified_outlined,
              size: 64,
              color: AppColors.primaryBlue,
            ),
            SizedBox(height: 16),
            Text(
              'BlockVerify',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
            ),
            SizedBox(height: 4),
            Text(
              'Fraud Detection for E-Commerce Supply Chain',
              style: TextStyle(fontSize: 13, color: Colors.black54),
            ),
            SizedBox(height: 32),
            CircularProgressIndicator(color: AppColors.primaryBlue),
          ],
        ),
      ),
    );
  }
}
