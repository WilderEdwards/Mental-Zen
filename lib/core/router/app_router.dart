import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mental_zen/core/widgets/main_shell.dart';
import 'package:mental_zen/providers/app_providers.dart';
import 'package:mental_zen/screens/journal/journal_editor_screen.dart';
import 'package:mental_zen/screens/journal/journal_library_screen.dart';
import 'package:mental_zen/screens/onboarding/first_launch_screen.dart';
import 'package:mental_zen/screens/onboarding/first_time_setup_screen.dart';
import 'package:mental_zen/screens/onboarding/sign_in_screen.dart';
import 'package:mental_zen/screens/reminders/reminders_screen.dart';
import 'package:mental_zen/screens/settings/settings_screen.dart';
import 'package:mental_zen/screens/support/resource_detail_screen.dart';
import 'package:mental_zen/screens/support/support_screen.dart';
import 'package:mental_zen/screens/today/mood_check_in_screen.dart';
import 'package:mental_zen/screens/today/today_screen.dart';
import 'package:mental_zen/screens/trends/trends_screen.dart';

/// ============================================================================
/// App Router (go_router)
/// ============================================================================
/// IMPORTANT: Keep a single GoRouter instance (never `ref.watch` inside the
/// provider body, or auth state changes will recreate GoRouter and reset the
/// user back to `/`). Use `refreshListenable` + `ref.read` in `redirect`.
/// ============================================================================
class _RouterRefreshNotifier extends ChangeNotifier {
  _RouterRefreshNotifier(Ref ref) {
    ref.listen<bool>(
      authProvider.select((s) => s.isSignedIn),
      (_, _) => notifyListeners(),
    );
  }
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier(ref);
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    initialLocation: '/',
    refreshListenable: refreshNotifier,
    redirect: (BuildContext context, GoRouterState state) {
      final isSignedIn = ref.read(authProvider).isSignedIn;
      final path = state.uri.path;
      final isPublic = path == '/' || path == '/sign-in' || path == '/setup';
      if (!isSignedIn && !isPublic) {
        return '/sign-in';
      }
      // A restored session should not sit on the welcome screen.
      if (isSignedIn && path == '/') {
        return '/today';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const FirstLaunchScreen(),
      ),
      GoRoute(
        path: '/sign-in',
        builder: (_, state) => SignInScreen(
          isNewAccount: state.uri.queryParameters['mode'] == 'new',
        ),
      ),
      GoRoute(
        path: '/setup',
        builder: (_, _) => const FirstTimeSetupScreen(),
      ),
      GoRoute(
        path: '/mood-check-in',
        builder: (_, _) => const MoodCheckInScreen(),
      ),
      GoRoute(
        path: '/journal/editor',
        builder: (_, state) => JournalEditorScreen(
          entryId: state.uri.queryParameters['id'],
        ),
      ),
      GoRoute(
        path: '/support/:id',
        builder: (_, state) => ResourceDetailScreen(
          resourceId: state.pathParameters['id'] ?? 'res-grounding',
        ),
      ),
      GoRoute(
        path: '/settings',
        builder: (_, _) => const SettingsScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (_, _, navigationShell) =>
            MainShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/today',
                builder: (_, _) => const TodayScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/journal',
                builder: (_, _) => const JournalLibraryScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/trends',
                builder: (_, _) => const TrendsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/reminders',
                builder: (_, _) => const RemindersScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/support',
                builder: (_, _) => const SupportScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});
