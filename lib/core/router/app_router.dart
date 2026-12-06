import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/splash/splash_screen.dart';
import '../../features/onboarding/onboarding_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/dashboard/presentation/dashboard_shell.dart';
import '../../features/dashboard/presentation/employee_dashboard.dart';
import '../../features/dashboard/presentation/manager_dashboard.dart';
import '../../features/dashboard/presentation/ceo_dashboard.dart';
import '../../features/performance/presentation/performance_screen.dart';
import '../../features/chat/presentation/chat_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/leave/presentation/leave_request_screen.dart';
import '../../features/notifications/presentation/notifications_screen.dart';
import '../../features/team/presentation/team_availability_screen.dart';
import '../../features/attendance/presentation/attendance_history_screen.dart';
import '../../features/reports/presentation/reports_screen.dart';
import '../../features/settings/presentation/about_screen.dart';
import '../../features/settings/presentation/edit_profile_screen.dart';
import '../../features/settings/presentation/help_support_screen.dart';
import '../../features/settings/presentation/language_screen.dart';
import '../../features/settings/presentation/notification_settings_screen.dart';
import '../../features/settings/presentation/privacy_security_screen.dart';
import '../data/providers.dart';
import '../data/models/user.dart';
import '../l10n/app_localizations.dart';

/// Rebuilds its branch child when the app language changes.
///
/// Stateful shell branches are kept alive inside an [IndexedStack], and the
/// branch roots are `const` widgets. Without an explicit dependency on the
/// localizations, those offstage branches are skipped during a locale change
/// and keep showing the previous language until they are rebuilt for some
/// other reason. Reading the localizations here marks this wrapper dirty so a
/// fresh child instance is built while the screen state is preserved.
class _LocaleAwareBranch extends StatelessWidget {
  const _LocaleAwareBranch({required this.builder});

  final Widget Function() builder;

  @override
  Widget build(BuildContext context) {
    // Registers the dependency; do not remove even though the value is unused.
    Localizations.of<AppLocalizations>(context, AppLocalizations);
    return builder();
  }
}

final GlobalKey<NavigatorState> _rootNavigatorKey = GlobalKey<NavigatorState>();

final appRouterProvider = Provider<GoRouter>((ref) {
  // Keep one router instance. Watching auth state here used to rebuild the
  // router on every auth change, which reset navigation to /splash and could
  // trap the app on the splash screen.
  final authStateListenable = ValueNotifier<AuthState>(
    ref.read(authStateProvider),
  );
  ref.listen<AuthState>(
    authStateProvider,
    (_, next) => authStateListenable.value = next,
  );
  ref.onDispose(authStateListenable.dispose);

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/splash',
    refreshListenable: authStateListenable,
    redirect: (context, state) {
      final isOnAuthRoute =
          state.matchedLocation == '/login' ||
          state.matchedLocation == '/onboarding' ||
          state.matchedLocation == '/splash';
      final isAuthenticated = authStateListenable.value.isAuthenticated;

      if (!isAuthenticated && !isOnAuthRoute) {
        return '/login';
      }
      if (isAuthenticated && isOnAuthRoute) {
        return '/dashboard';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            DashboardShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/dashboard',
                builder: (context, state) =>
                    _LocaleAwareBranch(builder: () => _RoleDashboard()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/performance',
                builder: (context, state) =>
                    _LocaleAwareBranch(builder: () => PerformanceScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/team',
                builder: (context, state) =>
                    _LocaleAwareBranch(builder: () => TeamAvailabilityScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/chat',
                builder: (context, state) =>
                    _LocaleAwareBranch(builder: () => ChatScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                builder: (context, state) =>
                    _LocaleAwareBranch(builder: () => ProfileScreen()),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/leave-request',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const LeaveRequestScreen(),
      ),
      GoRoute(
        path: '/notifications',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/team-availability',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const TeamAvailabilityScreen(),
      ),
      GoRoute(
        path: '/attendance-history',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const AttendanceHistoryScreen(),
      ),
      GoRoute(
        path: '/reports',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const ReportsScreen(),
      ),
      GoRoute(
        path: '/settings/edit-profile',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const EditProfileScreen(),
      ),
      GoRoute(
        path: '/settings/notifications',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const NotificationSettingsScreen(),
      ),
      GoRoute(
        path: '/settings/privacy',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const PrivacySecurityScreen(),
      ),
      GoRoute(
        path: '/settings/language',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const LanguageScreen(),
      ),
      GoRoute(
        path: '/settings/help',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const HelpSupportScreen(),
      ),
      GoRoute(
        path: '/settings/about',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const AboutScreen(),
      ),
    ],
  );
});

class _RoleDashboard extends ConsumerWidget {
  const _RoleDashboard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authRepo = ref.watch(authRepositoryProvider);
    final user = authRepo.currentUser;

    // Non-const on purpose: a const instance would short-circuit rebuilds when
    // the language changes, leaving the dashboard in the previous language.
    if (user == null) return EmployeeDashboard();

    return switch (user.role) {
      UserRole.ceo => CeoDashboard(),
      UserRole.seniorManager ||
      UserRole.departmentManager ||
      UserRole.admin => ManagerDashboard(),
      UserRole.employee => EmployeeDashboard(),
    };
  }
}
