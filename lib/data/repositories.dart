// Repository interfaces: the contract between screens and the backend.
//
// Screens depend on these abstract classes only. The concrete implementation
// (FakeBackend in memory, or the Supabase one) is chosen once, in main.dart.
// See docs/03-arkhitektura.md §3.
//
// Every method throws ONLY [AppFailure]. Implementations translate their own
// exceptions (Supabase, network, timeouts) into AppFailure in one place —
// that is how we keep R-GEN-9 "never crash".

import '../domain/models.dart';

enum FailureCode {
  network,
  invalidCredentials,
  emailTaken,
  usernameTaken,
  invalidInput,
  notEnoughCoins,
  alreadyOwned,
  notOwned,
  itemNotFound,
  maxLivesReached,
  stageLocked,
  sessionExpired,
  unknown,
}

class AppFailure implements Exception {
  const AppFailure(this.code, [this.debugMessage]);

  final FailureCode code;

  /// For logs only. Never show it to the player.
  final String? debugMessage;

  /// Maps the backend error codes (docs/es/contrato-backend.md §5).
  factory AppFailure.fromBackendCode(String code) {
    final mapped = switch (code) {
      'invalid_input' => FailureCode.invalidInput,
      'username_taken' => FailureCode.usernameTaken,
      'not_enough_coins' => FailureCode.notEnoughCoins,
      'already_owned' => FailureCode.alreadyOwned,
      'not_owned' => FailureCode.notOwned,
      'item_not_found' => FailureCode.itemNotFound,
      'max_lives_reached' => FailureCode.maxLivesReached,
      'stage_locked' => FailureCode.stageLocked,
      'invalid_credentials' => FailureCode.invalidCredentials,
      _ => FailureCode.unknown,
    };
    return AppFailure(mapped, code);
  }

  @override
  String toString() => 'AppFailure($code, $debugMessage)';
}

abstract class AuthRepository {
  /// R-AUTH-1..7. Does NOT log the user in: after success the UI goes to the
  /// login screen (R-AUTH-7).
  Future<void> register({
    required String email,
    required String username,
    required String password,
  });

  /// R-AUTH-8: [identifier] is a username OR an e-mail.
  /// Wrong username and wrong password give the SAME error
  /// (invalidCredentials), so nobody can probe which usernames exist.
  Future<Profile> login({
    required String identifier,
    required String password,
  });

  /// Bonus B-6 (persistent login): profile of a saved session, or null.
  Future<Profile?> restoreSession();

  Future<void> logout();

  /// R-SET-3. Re-checks the current password first.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  });

  /// R-SET-4.
  Future<void> changeUsername(String newUsername);

  /// R-SET-2. Re-checks the password first; removes all data of the user.
  Future<void> deleteAccount({required String password});
}

abstract class ProfileRepository {
  /// Fresh profile of the logged-in player (R-MENU-1, R-MENU-2).
  Future<Profile> me();
}

abstract class ProgressRepository {
  /// R-DONE-1.
  Future<List<StageProgress>> completedStages();

  /// R-STG-12, R-DONE-2. Call ONLY for a won stage; a loss changes nothing.
  /// Safe to retry with the same [StageResult.attemptId].
  Future<SubmitOutcome> submitStageResult(StageResult result);

  /// R-SET-1.
  Future<void> resetProgress();
}

abstract class ShopRepository {
  /// Items the player can buy now, with effective prices (R-SHOP-2, R-SHOP-6).
  Future<List<ShopItem>> shop();

  /// R-SHOP-4, R-SHOP-7. Atomic on the backend.
  Future<PurchaseOutcome> buy(String itemId);

  /// R-INV-1, R-INV-3. Owned skins, without Life+.
  Future<List<InventoryItem>> inventory();

  /// R-INV-2. [itemId] null = remove the skin of that kind.
  Future<void> equip(ItemKind kind, String? itemId);
}

abstract class LeaderboardRepository {
  /// R-LB-1..3. Always fetched fresh (no cache), as the subject asks.
  Future<Leaderboard> leaderboard();
}
