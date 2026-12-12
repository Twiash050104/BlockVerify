import 'package:firebase_auth/firebase_auth.dart' as fb_auth;
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'firebase_options.dart';
import 'models/enums.dart';
import 'models/user_model.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/splash_screen.dart';
import 'screens/customer/customer_home.dart';
import 'screens/hub/hub_home.dart';
import 'screens/manufacturer/manufacturer_home.dart';
import 'services/auth_service.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(const BlockVerifyApp());
}

class BlockVerifyApp extends StatelessWidget {
  const BlockVerifyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BlockVerify',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: const AuthGate(),
    );
  }
}

/// Root router: shows Login/Register while signed out, and the correct
/// role-based home once signed in. Firebase session persistence means a
/// previously logged-in user lands straight on their dashboard.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final _authService = AuthService();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<fb_auth.User?>(
      stream: _authService.authStateChanges,
      builder: (context, authSnapshot) {
        if (authSnapshot.connectionState == ConnectionState.waiting) {
          return const SplashScreen();
        }

        final user = authSnapshot.data;
        if (user == null) {
          return const LoginScreen();
        }

        return StreamBuilder<UserModel?>(
          stream: _authService.userProfileStream(user.uid),
          builder: (context, profileSnapshot) {
            if (profileSnapshot.connectionState == ConnectionState.waiting) {
              return const SplashScreen();
            }

            final profile = profileSnapshot.data;
            if (profile == null) {
              return _ProfileMissingScreen(authService: _authService);
            }

            return _RoleRouter(profile: profile);
          },
        );
      },
    );
  }
}

class _ProfileMissingScreen extends StatelessWidget {
  const _ProfileMissingScreen({required this.authService});

  final AuthService authService;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: AppColors.error),
              const SizedBox(height: 12),
              const Text(
                "We couldn't find a profile for this account.",
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: authService.logout,
                child: const Text('Log Out'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sends a signed-in user to their role's bottom-navigation shell (brief
/// section 4). Each shell owns its own Dashboard/Shipments/Issues/Profile
/// (or Home/Orders/Issues/Profile) tabs.
class _RoleRouter extends StatelessWidget {
  const _RoleRouter({required this.profile});

  final UserModel profile;

  @override
  Widget build(BuildContext context) {
    switch (profile.role) {
      case UserRole.manufacturer:
        return ManufacturerHome(profile: profile);
      case UserRole.hub:
        return HubHome(profile: profile);
      case UserRole.customer:
        return CustomerHome(profile: profile);
    }
  }
}
