// Dependency injection and shared state (ADR-005).
//
// Repositories are "holes" that main.dart fills (overrideWithValue) with the
// fake or the real backend. Screens never create a backend themselves.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repositories.dart';
import '../data/stage_catalog.dart';
import '../domain/models.dart';

Never _notOverridden(String name) =>
    throw UnimplementedError('$name must be overridden in main.dart');

final stageCatalogProvider =
    Provider<StageCatalog>((ref) => _notOverridden('stageCatalogProvider'));
final authRepoProvider =
    Provider<AuthRepository>((ref) => _notOverridden('authRepoProvider'));
final profileRepoProvider =
    Provider<ProfileRepository>((ref) => _notOverridden('profileRepoProvider'));
final progressRepoProvider = Provider<ProgressRepository>(
    (ref) => _notOverridden('progressRepoProvider'));
final shopRepoProvider =
    Provider<ShopRepository>((ref) => _notOverridden('shopRepoProvider'));
final leaderboardRepoProvider = Provider<LeaderboardRepository>(
    (ref) => _notOverridden('leaderboardRepoProvider'));

/// The logged-in player, or null. The router watches it: null = login screen.
final sessionProvider =
    NotifierProvider<SessionNotifier, Profile?>(SessionNotifier.new);

class SessionNotifier extends Notifier<Profile?> {
  @override
  Profile? build() => null;

  Future<void> login(String identifier, String password) async {
    state = await ref
        .read(authRepoProvider)
        .login(identifier: identifier.trim(), password: password);
  }

  /// Bonus B-6: picks up a saved session, if any.
  Future<void> restore() async {
    state = await ref.read(authRepoProvider).restoreSession();
  }

  /// Reloads the profile from the backend (coins, score, skins…).
  Future<void> refresh() async {
    if (state == null) return;
    state = await ref.read(profileRepoProvider).me();
  }

  /// Applies a known change without a network round-trip.
  void replace(Profile profile) => state = profile;

  /// Local state is cleared even if the backend call fails: the player
  /// asked to leave, and must be able to.
  Future<void> logout() async {
    try {
      await ref.read(authRepoProvider).logout();
    } finally {
      state = null;
    }
  }
}

// Screen data. autoDispose = dropped when the screen closes, so every
// opening fetches fresh data (R-LB-3 asks this for the leaderboard).

final completedStagesProvider = FutureProvider.autoDispose<List<StageProgress>>(
    (ref) => ref.watch(progressRepoProvider).completedStages());

final leaderboardProvider = FutureProvider.autoDispose<Leaderboard>(
    (ref) => ref.watch(leaderboardRepoProvider).leaderboard());

final shopProvider = FutureProvider.autoDispose<List<ShopItem>>(
    (ref) => ref.watch(shopRepoProvider).shop());

final inventoryProvider = FutureProvider.autoDispose<List<InventoryItem>>(
    (ref) => ref.watch(shopRepoProvider).inventory());
