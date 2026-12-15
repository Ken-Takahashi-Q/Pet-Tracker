import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/auth/auth_provider.dart';
import '../features/auth/auth_screen.dart';
import '../features/events/more_types_screen.dart';
import '../features/household/household_screen.dart';
import '../features/pets/create_pet_screen.dart';
import '../features/pets/pet_profile_screen.dart';
import '../features/reminders/reminders_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/settings/subcategory_management_screen.dart';
import 'app_shell.dart';
import 'routes.dart';

class _AuthRefreshListenable extends ChangeNotifier {
  void notify() => notifyListeners();
}

/// Declarative GoRouter configuration for tabs, sub-screens, and deep links.
final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshListenable = _AuthRefreshListenable();
  ref.listen<AuthState>(authProvider, (_, _) => refreshListenable.notify());
  ref.onDispose(refreshListenable.dispose);

  return GoRouter(
    initialLocation: '/',
    refreshListenable: refreshListenable,
    redirect: (context, state) {
      final auth = ref.read(authProvider);
      final onAuthRoute = state.matchedLocation == AppRoutes.signIn;
      final isManageAccount = state.uri.queryParameters['manage'] == '1';

      if (!auth.isInitialized) {
        return onAuthRoute ? null : AppRoutes.signIn;
      }
      if (!auth.isSignedIn) {
        return (onAuthRoute && !isManageAccount) ? null : AppRoutes.signIn;
      }
      if (onAuthRoute && !isManageAccount) {
        return '/';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const AppShell(),
      ),
      GoRoute(
        path: AppRoutes.addPet,
        pageBuilder: (context, state) => CustomTransitionPage<String>(
          key: state.pageKey,
          child: const CreatePetScreen(),
          transitionsBuilder: (context, animation, _, child) {
            final curved = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
            );
            return FadeTransition(
              opacity: curved,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.08),
                  end: Offset.zero,
                ).animate(curved),
                child: child,
              ),
            );
          },
        ),
      ),
      GoRoute(
        path: AppRoutes.petProfile,
        builder: (context, state) => PetProfileScreen(
          petId: state.pathParameters['petId']!,
        ),
      ),
      GoRoute(
        path: AppRoutes.reminders,
        builder: (context, state) => const RemindersScreen(),
      ),
      GoRoute(
        path: AppRoutes.signIn,
        builder: (context, state) => const AuthScreen(),
      ),
      GoRoute(
        path: AppRoutes.settings,
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: AppRoutes.subcategories,
        builder: (context, state) => const SubcategoryManagementScreen(),
      ),
      GoRoute(
        path: AppRoutes.moreEventTypes,
        builder: (context, state) => const MoreTypesScreen(),
      ),
      GoRoute(
        path: AppRoutes.household,
        builder: (context, state) => const HouseholdScreen(),
      ),
    ],
  );
});
