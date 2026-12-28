import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'screens/admin_login_screen.dart';
import 'screens/auth_screen.dart';
import 'screens/home_screen.dart';
import 'screens/landing_screen.dart';
import 'screens/subscription_screen.dart';
import 'services/admin_analytics_service.dart';
import 'services/license_service.dart';
import 'services/locale_service.dart';
import 'services/web_url_strategy.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  configureWebUrlStrategy();
  await LocaleService.instance.initialize();
  await LicenseService.instance.initialize();
  if (!SmartExamGraderApp.isCurrentUrlAdmin()) {
    AdminAnalyticsService.instance.logSiteVisit();
  }
  runApp(const SmartExamGraderApp());
}

class SmartExamGraderApp extends StatelessWidget {
  static const String adminRoutePath = '/saranoza-panel';

  const SmartExamGraderApp({super.key});

  static String _normalizePath(String? raw) {
    if (raw == null || raw.isEmpty) return '/';
    final uri = Uri.tryParse(raw);
    var path = (uri?.path ?? raw).trim();
    if (path.isEmpty) return '/';
    if (!path.startsWith('/')) path = '/$path';
    if (path.length > 1 && path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    return path.toLowerCase();
  }

  static bool isAdminRoute(String? routeName) {
    return _normalizePath(routeName) == adminRoutePath;
  }

  static bool isInitialAdminRoute(String? initialRouteName) {
    if (isAdminRoute(initialRouteName)) return true;
    if (kIsWeb &&
        (initialRouteName == null ||
            initialRouteName.isEmpty ||
            initialRouteName == '/')) {
      if (_normalizePath(Uri.base.path) == adminRoutePath) return true;
      final fragment = Uri.base.fragment.trim();
      if (fragment.isNotEmpty && _normalizePath(fragment) == adminRoutePath) {
        return true;
      }
    }
    return false;
  }

  static bool isCurrentUrlAdmin() {
    final defaultRoute =
        WidgetsBinding.instance.platformDispatcher.defaultRouteName;
    return isInitialAdminRoute(defaultRoute);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Locale>(
      valueListenable: LocaleService.instance.notifier,
      builder: (context, currentLocale, _) {
        final isEn = currentLocale.languageCode == 'en';
        return MaterialApp(
          title: isEn ? 'Smart Exam Grader' : 'مصحح الاختبارات',
          debugShowCheckedModeBanner: false,
          locale: currentLocale,
          supportedLocales: const [
            Locale('ar'),
            Locale('en'),
          ],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: ThemeData(
            useMaterial3: true,
            fontFamily: isEn ? null : 'ArialBold',
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF1D4ED8),
              brightness: Brightness.light,
            ),
            scaffoldBackgroundColor: const Color(0xFFF5F7FB),
            appBarTheme: const AppBarTheme(
              centerTitle: true,
              elevation: 0,
              scrolledUnderElevation: 1,
            ),
            cardTheme: CardThemeData(
              elevation: 0,
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: Colors.grey.shade200),
              ),
            ),
            inputDecorationTheme: InputDecorationTheme(
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.grey.shade300),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.grey.shade300),
              ),
            ),
          ),
          onGenerateInitialRoutes: (String initialRouteName) {
            if (isInitialAdminRoute(initialRouteName)) {
              return [
                MaterialPageRoute<void>(
                  settings: const RouteSettings(name: adminRoutePath),
                  builder: (_) => const AdminLoginScreen(),
                ),
              ];
            }
            return [
              MaterialPageRoute<void>(
                settings: const RouteSettings(name: '/'),
                builder: (_) => const _AppRoot(),
              ),
            ];
          },
          onGenerateRoute: (RouteSettings settings) {
            if (isAdminRoute(settings.name)) {
              return MaterialPageRoute<void>(
                settings: const RouteSettings(name: adminRoutePath),
                builder: (_) => const AdminLoginScreen(),
              );
            }
            return MaterialPageRoute<void>(
              settings: const RouteSettings(name: '/'),
              builder: (_) => const _AppRoot(),
            );
          },
        );
      },
    );
  }
}

class _AppRoot extends StatelessWidget {
  const _AppRoot();

  @override
  Widget build(BuildContext context) {
    return LandingScreen(
      onEnterApp: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const _LicenseGate()),
        );
      },
    );
  }
}

class _LicenseGate extends StatefulWidget {
  /// Require user login & enforce 7-day trial when entering the app from the Landing Page.
  static const bool requireUserLogin = true;

  const _LicenseGate();

  @override
  State<_LicenseGate> createState() => _LicenseGateState();
}

class _LicenseGateState extends State<_LicenseGate> {
  UserLicenseInfo? _license;
  bool _checking = true;
  String? _connectionError;

  @override
  void initState() {
    super.initState();
    _checkLicense();
  }

  Future<void> _checkLicense() async {
    if (!_LicenseGate.requireUserLogin ||
        !LicenseService.instance.isFirebaseReady) {
      if (!mounted) return;
      setState(() {
        _license = const UserLicenseInfo(
          uid: 'local',
          email: '',
          displayName: '',
          state: LicenseState.unconfigured,
        );
        _checking = false;
      });
      return;
    }

    setState(() {
      _checking = true;
      _connectionError = null;
    });

    try {
      final info = await LicenseService.instance.fetchCurrentLicense();
      if (!mounted) return;
      setState(() {
        _license = info;
        _checking = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _connectionError = tr(
          'يتطلب البرنامج اتصالاً بالإنترنت للتحقق من صلاحية الحساب.\n($e)',
          'An internet connection is required to verify your account license.\n($e)',
        );
        _checking = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    watchLocale(context);
    if (_checking) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 14),
              Text(
                tr(
                  'جارٍ التحقق من صلاحية الحساب عبر الخادم...',
                  'Verifying your account license with the server...',
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_connectionError != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.wifi_off_rounded,
                          size: 52, color: Colors.orange),
                      const SizedBox(height: 12),
                      Text(
                        _connectionError!,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _checkLicense,
                        icon: const Icon(Icons.refresh_rounded),
                        label: Text(tr('إعادة المحاولة', 'Try Again')),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final license = _license!;
    if (license.state == LicenseState.unauthenticated) {
      return AuthScreen(
        onAuthenticated: (info) => setState(() => _license = info),
      );
    }

    if (!license.hasAccess) {
      return SubscriptionScreen(
        license: license,
        onLicenseUpdated: (info) => setState(() => _license = info),
        onSignedOut: _checkLicense,
      );
    }

    return HomeScreen(
      license: license.state == LicenseState.unconfigured ? null : license,
      onLicenseChanged: (info) => setState(() => _license = info),
      onSignedOut: _checkLicense,
    );
  }
}
