// All routes in one place. The redirect is the "bouncer at the door":
// no session -> only /login and /register exist (R-GEN-1).
//
// Everything after login is nested under /menu, so the back button from
// any screen returns to the menu instead of closing the app.

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/login_screen.dart';
import '../features/auth/register_screen.dart';
import '../features/inventory/inventory_screen.dart';
import '../features/leaderboard/leaderboard_screen.dart';
import '../features/menu/menu_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/shop/shop_screen.dart';
import '../features/stages/completed_stages_screen.dart';
import '../features/stages/stage_screen.dart';
import '../domain/models.dart';
import 'providers.dart';

abstract final class Routes {
  static const login = '/login';
  static const register = '/register';
  static const menu = '/menu';
  static const completed = '/menu/completed';
  static const leaderboard = '/menu/leaderboard';
  static const shop = '/menu/shop';
  static const inventory = '/menu/inventory';
  static const settings = '/menu/settings';

  static String stage(int id) => '/menu/stage/$id';
}

final routerProvider = Provider<GoRouter>((ref) {
  // go_router needs a Listenable to know WHEN to re-run redirect.
  // We bump it only when the player logs in or out — not on every coin.
  final authChanged = ValueNotifier<int>(0);
  ref.listen<Profile?>(sessionProvider, (previous, next) {
    if ((previous == null) != (next == null)) authChanged.value++;
  });
  ref.onDispose(authChanged.dispose);

  return GoRouter(
    initialLocation: Routes.login,
    refreshListenable: authChanged,
    redirect: (context, state) {
      final loggedIn = ref.read(sessionProvider) != null;
      final path = state.uri.path;
      final onAuthPage = path == Routes.login || path == Routes.register;
      if (!loggedIn && !onAuthPage) return Routes.login;
      if (loggedIn && onAuthPage) return Routes.menu;
      return null; // stay where you are
    },
    routes: [
      GoRoute(path: Routes.login, builder: (_, _) => const LoginScreen()),
      GoRoute(
          path: Routes.register, builder: (_, _) => const RegisterScreen()),
      GoRoute(
        path: Routes.menu,
        builder: (_, _) => const MenuScreen(),
        routes: [
          GoRoute(
            path: 'stage/:id',
            builder: (_, state) => StageScreen(
              stageId: int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
            ),
          ),
          GoRoute(
              path: 'completed',
              builder: (_, _) => const CompletedStagesScreen()),
          GoRoute(
              path: 'leaderboard',
              builder: (_, _) => const LeaderboardScreen()),
          GoRoute(path: 'shop', builder: (_, _) => const ShopScreen()),
          GoRoute(
              path: 'inventory', builder: (_, _) => const InventoryScreen()),
          GoRoute(
              path: 'settings', builder: (_, _) => const SettingsScreen()),
        ],
      ),
    ],
  );
});
