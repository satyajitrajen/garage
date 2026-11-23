import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'widgets/readable_width.dart';

import 'data/api/api_client.dart';
import 'data/api/api_config.dart';
import 'data/api/api_garage_repository.dart';
import 'data/garage_repository.dart';
import 'data/mock/mock_garage_repository.dart';
import 'providers/auth_provider.dart';
import 'providers/garage_provider.dart';
import 'screens/auth/accept_invite_screen.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/verify_email_screen.dart';
import 'theme/app_scale.dart';
import 'theme/app_theme.dart';
import 'screens/main_navigation_screen.dart';
import 'screens/settings/deletion_pending_screen.dart';
import 'services/push_notification_service.dart';
import 'services/app_analytics.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Fonts ship in assets/google_fonts; never fetch them over the network.
  GoogleFonts.config.allowRuntimeFetching = false;
  LicenseRegistry.addLicense(() async* {
    for (final family in ['Manrope', 'Poppins']) {
      final text = await rootBundle.loadString(
        'assets/google_fonts/$family-OFL.txt',
      );
      yield LicenseEntryWithLineBreaks([family], text);
    }
  });
  // Mock mode never talks to the backend, so it has no use for push.
  if (!ApiConfig.useMock) {
    await PushNotificationService.instance.initialize();
  }
  // First-party usage/crash analytics for the Nexory admin panel. The key is
  // a per-app ingestion key (not a secret); override with --dart-define.
  if (!ApiConfig.useMock) {
    await AppAnalytics.instance.init(
      appKey: const String.fromEnvironment(
        'NX_APP_KEY',
        defaultValue: 'nxapp_f18a42ebbb54c74409b510527018014cca82b69cb6cde371',
      ),
      appVersion: '1.0.0+5',
    );
  }

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
    ),
  );

  runApp(const NTGarageApp());
}

class NTGarageApp extends StatelessWidget {
  const NTGarageApp({super.key, this.repository});

  /// When provided (tests), boots the mock-style shell over that repository,
  /// bypassing ApiConfig routing, AuthProvider.init and secure storage.
  final GarageRepository? repository;

  @override
  Widget build(BuildContext context) {
    // Mock mode preserves the old offline behaviour with zero setup. Pass
    // `--dart-define=USE_MOCK=false` (and `--dart-define=API_BASE_URL=...`)
    // to talk to the Go backend. A test-injected [repository] always takes
    // the mock-style shell.
    final GarageRepository? repo =
        repository ?? (ApiConfig.useMock ? MockGarageRepository() : null);
    if (repo != null) {
      return MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>(create: (_) => AuthProvider()),
          ChangeNotifierProvider<GarageProvider>(
            create: (_) => GarageProvider(repo)..load(),
          ),
        ],
        child: MaterialApp(
          title: 'NT Garage',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          // Transit Red is light-only (design system §6).
          themeMode: ThemeMode.light,
          builder: (context, child) => AppScale.wrap(
            context,
            child == null ? null : ReadableWidth(child: child),
          ),
          home: const MainNavigationScreen(),
        ),
      );
    }

    final apiClient = ApiClient();
    final auth = AuthProvider(client: apiClient)..init();
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProxyProvider<AuthProvider, GarageProvider>(
          create: (_) => GarageProvider(ApiGarageRepository(apiClient)),
          update: (_, auth, garage) {
            garage ??= GarageProvider(ApiGarageRepository(apiClient));
            // Keep the repository pointed at the active garage.
            apiClient.garageId = auth.garageId;
            // Register this device for the active garage's pushes.
            final gid = auth.garageId;
            if (auth.isAuthenticated && gid != null) {
              PushNotificationService.instance.register(apiClient, gid);
            }
            return garage;
          },
        ),
      ],
      child: MaterialApp(
        title: 'NT Garage',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        // Transit Red is light-only (design system §6).
        themeMode: ThemeMode.light,
        builder: (context, child) => AppScale.wrap(
          context,
          child == null ? null : ReadableWidth(child: child),
        ),
        navigatorObservers: [AppAnalytics.instance.observer],
        home: const AppGate(),
      ),
    );
  }
}

/// Decides between splash → login → garage-gated main UI.
class AppGate extends StatefulWidget {
  const AppGate({super.key});

  @override
  State<AppGate> createState() => _AppGateState();
}

class _AppGateState extends State<AppGate> {
  String? _loadedGarage;
  bool _loadScheduled = false;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    if (auth.isInitializing) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!auth.isAuthenticated) {
      _loadedGarage = null;
      _loadScheduled = false;
      return const LoginScreen();
    }
    final deleteAt = auth.user?.deletionScheduledAt;
    if (deleteAt != null) {
      return DeletionPendingScreen(deleteAt: deleteAt);
    }
    // Enforced: a fresh account cannot use the app until the email is
    // verified. The screen offers resend / token paste, and sign-out (for
    // dev mail setups where the link never lands).
    if (!auth.isEmailVerified) {
      return VerifyEmailScreen(email: auth.user?.email);
    }
    if (auth.garageId == null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.store_outlined, size: 40),
                const SizedBox(height: 12),
                const Text(
                  'No active garage on this account.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                const Text(
                  'If you were invited, paste the invite link to join.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const AcceptInviteScreen(),
                    ),
                  ),
                  child: const Text('Accept invite'),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: auth.logout,
                  child: const Text('Sign out'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // (Re)load garage data after sign-in or garage switch, exactly once per
    // garage id. Post-frame so we never call load() during build.
    if (_loadedGarage != auth.garageId && !_loadScheduled) {
      _loadScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        try {
          await context.read<GarageProvider>().load();
          _loadedGarage = auth.garageId;
        } catch (_) {
          // loadError is surfaced by MainNavigationScreen with retry.
          _loadedGarage = auth.garageId;
        } finally {
          _loadScheduled = false;
          if (mounted) setState(() {});
        }
      });
    }

    return const MainNavigationScreen();
  }
}
