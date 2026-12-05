import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide LocalStorage;
import 'core/config/app_config.dart';
import 'core/constants/app_strings.dart';
import 'core/l10n/app_localizations.dart';
import 'core/l10n/locale_provider.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_provider.dart';
import 'core/router/app_router.dart';
import 'core/data/datasources/local_storage.dart';
import 'core/data/providers.dart';
import 'core/platform/platform_init.dart';

final themeProviderOverride = ChangeNotifierProvider<ThemeProvider>(
  (ref) => ThemeProvider(),
);

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!AppConfig.hasSupabaseConfig) {
    runApp(const StartupErrorApp(
      message: 'Supabase is not configured.\n\n'
          'Run the app with:\n'
          'flutter run --dart-define=SUPABASE_URL=<url> '
          '--dart-define=SUPABASE_ANON_KEY=<anon key>',
    ));
    return;
  }

  await initializePlatformServices();

  try {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabaseAnonKey,
    );
  } catch (error) {
    runApp(StartupErrorApp(message: 'Could not reach Supabase.\n\n$error'));
    return;
  }

  final prefs = await SharedPreferences.getInstance();
  const secureStorage = FlutterSecureStorage();

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
  };

  ErrorWidget.builder = (details) {
    return Material(
      color: Colors.transparent,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'An error occurred: ${details.exceptionAsString()}',
            style: const TextStyle(color: Colors.red),
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  };

  runApp(
    ProviderScope(
      overrides: [
        localStorageProvider.overrideWithValue(LocalStorage(prefs, secureStorage)),
      ],
      child: const ElevateHRApp(),
    ),
  );
}

class StartupErrorApp extends StatelessWidget {
  final String message;

  const StartupErrorApp({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppStrings.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.settings_ethernet_rounded, size: 56),
                  const SizedBox(height: 16),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ElevateHRApp extends ConsumerWidget {
  const ElevateHRApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final themeProvider = ref.watch(themeProviderOverride);
    final locale = ref.watch(localeProviderOverride).locale;

    // Resolve before descendants build so AppStrings getters and models see the
    // same locale as the MaterialApp.
    AppLocalizations.current = AppLocalizations(locale);

    return MaterialApp.router(
      title: AppStrings.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeProvider.themeMode,
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      // The locale provider keeps AppLocalizations.current in sync before it
      // notifies listeners. Do not re-read Localizations.localeOf() here: during
      // a locale change the inherited locale can still be the previous value,
      // which would overwrite the new lookup while children rebuild.
      builder: (context, child) => child ?? const SizedBox.shrink(),
      routerConfig: router,
    );
  }
}
