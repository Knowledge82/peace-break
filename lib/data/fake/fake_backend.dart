// In-memory implementation of every repository.
//
// Why it exists (docs/03-arkhitektura.md §5):
//  1. Screens can be built before the Supabase backend is ready.
//  2. It is an executable copy of the rules in docs/04 — its tests are the
//     spec that the SQL must also satisfy.
//  3. Offline demo as plan B (we say so honestly to the evaluator).
//
// DEV ONLY. Passwords are kept in plain text in memory because nothing here
// is ever persisted or shipped as a real backend. Real hashing is done by
// Supabase Auth (ADR-002) — never copy this approach into real code.

import '../../domain/models.dart';
import '../../domain/rules.dart';
import '../../domain/validators.dart';
import '../repositories.dart';

/// Static info about a stage that the backend needs (name + limits used for
/// the plausibility check of ADR-003).
class StageInfo {
  const StageInfo({
    required this.name,
    required this.maxScore,
    required this.maxCoins,
  });

  final String name;
  final int maxScore;
  final int maxCoins;
}

class _CatalogItem {
  const _CatalogItem(this.id, this.kind, this.name, this.description,
      this.basePrice);

  final String id;
  final ItemKind kind;
  final String name;
  final String description;
  final int basePrice;
}

/// Same catalog as docs/04 §5.
const List<_CatalogItem> _catalog = [
  _CatalogItem('life_plus', ItemKind.lifePlus, 'Life+',
      'Permanently increases your maximum lives by one.',
      Rules.lifePlusBasePrice),
  _CatalogItem('paddle_wood', ItemKind.paddleSkin, 'Wooden paddle',
      'A sturdy paddle with a warm wooden look.', 800),
  _CatalogItem('paddle_neon', ItemKind.paddleSkin, 'Neon paddle',
      'Glows in the dark. Does not make you better. Probably.', 1500),
  _CatalogItem('ball_fire', ItemKind.ballSkin, 'Fire ball',
      'Leaves a trail of flames (purely cosmetic).', 800),
  _CatalogItem('ball_pixel', ItemKind.ballSkin, 'Pixel ball',
      'Straight out of the 80s.', 1500),
];

class _UserRecord {
  _UserRecord({
    required this.id,
    required this.email,
    required this.username,
    required this.password,
  });

  final String id;
  final String email;
  String username;
  String password;
  int coins = 0;
  int maxLives = Rules.baseLives;
  int totalScore = 0;
  final Map<int, int> best = {};
  final Set<String> owned = {};
  String? equippedPaddle;
  String? equippedBall;
  final Set<String> attempts = {};
}

class FakeBackend
    implements
        AuthRepository,
        ProfileRepository,
        ProgressRepository,
        ShopRepository,
        LeaderboardRepository {
  FakeBackend({
    Map<int, StageInfo>? stages,
    this.latency = Duration.zero,
  }) : _stages = stages ?? _defaultStages();

  /// Pre-filled with 20 players of varying progress, like the real seed
  /// (R-GEN-8). The password is passed in so it is not hard-coded here.
  factory FakeBackend.seeded({
    required String password,
    Map<int, StageInfo>? stages,
    Duration latency = Duration.zero,
  }) {
    final backend = FakeBackend(stages: stages, latency: latency);
    backend._seed(password);
    return backend;
  }

  final Map<int, StageInfo> _stages;

  /// Artificial delay to see loading states in the UI.
  final Duration latency;

  /// Set to true to make every call fail with a network error, to test
  /// that screens survive it (R-GEN-9).
  bool offline = false;

  final Map<String, _UserRecord> _users = {};
  String? _sessionUserId;
  int _nextId = 1;

  static Map<int, StageInfo> _defaultStages() => {
        for (var i = 1; i <= Rules.stageCount; i++)
          i: StageInfo(name: 'Stage $i', maxScore: 100000, maxCoins: 10000),
      };

  // ---------------------------------------------------------------- helpers

  Future<void> _call() async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    if (offline) throw const AppFailure(FailureCode.network, 'fake offline');
  }

  _UserRecord get _me {
    final id = _sessionUserId;
    final user = id == null ? null : _users[id];
    if (user == null) throw const AppFailure(FailureCode.sessionExpired);
    return user;
  }

  _UserRecord? _byUsername(String username) {
    final key = Validators.normalizeUsername(username);
    for (final u in _users.values) {
      if (Validators.normalizeUsername(u.username) == key) return u;
    }
    return null;
  }

  _UserRecord? _byEmail(String email) {
    final key = email.trim().toLowerCase();
    for (final u in _users.values) {
      if (u.email == key) return u;
    }
    return null;
  }

  Profile _toProfile(_UserRecord u) => Profile(
        id: u.id,
        username: u.username,
        email: u.email,
        coins: u.coins,
        maxLives: u.maxLives,
        totalScore: u.totalScore,
        nextStage: Rules.nextStage(u.best.keys),
        equippedPaddle: u.equippedPaddle,
        equippedBall: u.equippedBall,
      );

  _CatalogItem _item(String id) => _catalog.firstWhere(
        (i) => i.id == id,
        orElse: () => throw const AppFailure(FailureCode.itemNotFound),
      );

  // ------------------------------------------------------------------- auth

  @override
  Future<void> register({
    required String email,
    required String username,
    required String password,
  }) async {
    await _call();
    if (Validators.email(email) != null ||
        Validators.username(username) != null ||
        Validators.password(password) != null) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    if (_byEmail(email) != null) throw const AppFailure(FailureCode.emailTaken);
    if (_byUsername(username) != null) {
      throw const AppFailure(FailureCode.usernameTaken);
    }
    final id = 'fake-${_nextId++}';
    _users[id] = _UserRecord(
      id: id,
      email: email.trim().toLowerCase(),
      username: username.trim(),
      password: password,
    );
  }

  @override
  Future<Profile> login({
    required String identifier,
    required String password,
  }) async {
    await _call();
    final user = Validators.looksLikeEmail(identifier)
        ? _byEmail(identifier)
        : _byUsername(identifier);
    // Same error for "no such user" and "wrong password" (no user probing).
    if (user == null || user.password != password) {
      throw const AppFailure(FailureCode.invalidCredentials);
    }
    _sessionUserId = user.id;
    return _toProfile(user);
  }

  @override
  Future<Profile?> restoreSession() async {
    await _call();
    final id = _sessionUserId;
    final user = id == null ? null : _users[id];
    return user == null ? null : _toProfile(user);
  }

  @override
  Future<void> logout() async {
    _sessionUserId = null; // no network needed: logout must always work
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _call();
    final me = _me;
    if (me.password != currentPassword) {
      throw const AppFailure(FailureCode.invalidCredentials);
    }
    if (Validators.password(newPassword) != null) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    me.password = newPassword;
  }

  @override
  Future<void> changeUsername(String newUsername) async {
    await _call();
    final me = _me;
    if (Validators.username(newUsername) != null) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    final other = _byUsername(newUsername);
    if (other != null && other.id != me.id) {
      throw const AppFailure(FailureCode.usernameTaken);
    }
    me.username = newUsername.trim();
  }

  @override
  Future<void> deleteAccount({required String password}) async {
    await _call();
    final me = _me;
    if (me.password != password) {
      throw const AppFailure(FailureCode.invalidCredentials);
    }
    _users.remove(me.id);
    _sessionUserId = null;
  }

  // ---------------------------------------------------------------- profile

  @override
  Future<Profile> me() async {
    await _call();
    return _toProfile(_me);
  }

  // --------------------------------------------------------------- progress

  @override
  Future<List<StageProgress>> completedStages() async {
    await _call();
    final ids = _me.best.keys.toList()..sort();
    return [
      for (final id in ids)
        StageProgress(
          stageId: id,
          name: _stages[id]?.name ?? 'Stage $id',
          bestScore: _me.best[id]!,
        ),
    ];
  }

  @override
  Future<SubmitOutcome> submitStageResult(StageResult result) async {
    await _call();
    final me = _me;

    // 1. Retry of an already processed attempt: answer, but pay nothing twice.
    if (me.attempts.contains(result.attemptId)) {
      final best = me.best[result.stageId] ?? 0;
      return SubmitOutcome(
        previousBest: best,
        newScore: result.score,
        savedBest: best,
        coinsAdded: 0,
        totalScore: me.totalScore,
        coins: me.coins,
        nextStage: Rules.nextStage(me.best.keys),
      );
    }

    // 2–3. Validation (the backend does the same, see contract §5.5).
    final info = _stages[result.stageId];
    if (!result.won || info == null) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    if (result.stageId > Rules.nextStage(me.best.keys)) {
      throw const AppFailure(FailureCode.stageLocked);
    }
    if (result.score < 0 ||
        result.score > info.maxScore ||
        result.coins < 0 ||
        result.coins > info.maxCoins) {
      throw const AppFailure(FailureCode.invalidInput);
    }

    // 4–7. Apply the rules from docs/04 §4.
    final previous = me.best[result.stageId];
    final applied = Rules.applyWin(
      previousBest: previous,
      newScore: result.score,
      coinsEarned: result.coins,
      totalScore: me.totalScore,
      coins: me.coins,
    );
    me.best[result.stageId] = applied.savedBest;
    me.totalScore = applied.totalScore;
    me.coins = applied.coins;
    me.attempts.add(result.attemptId);

    return SubmitOutcome(
      previousBest: previous,
      newScore: result.score,
      savedBest: applied.savedBest,
      coinsAdded: result.coins,
      totalScore: me.totalScore,
      coins: me.coins,
      nextStage: Rules.nextStage(me.best.keys),
    );
  }

  @override
  Future<void> resetProgress() async {
    await _call();
    final me = _me;
    me
      ..best.clear()
      ..owned.clear()
      ..attempts.clear()
      ..coins = 0
      ..totalScore = 0
      ..maxLives = Rules.baseLives
      ..equippedPaddle = null
      ..equippedBall = null;
  }

  // ------------------------------------------------------------------- shop

  @override
  Future<List<ShopItem>> shop() async {
    await _call();
    final me = _me;
    final items = <ShopItem>[];
    for (final item in _catalog) {
      final int? price;
      if (item.kind == ItemKind.lifePlus) {
        price = Rules.lifePlusPrice(me.maxLives);
      } else {
        price = me.owned.contains(item.id) ? null : item.basePrice;
      }
      if (price == null) continue; // not available (R-SHOP-6)
      items.add(ShopItem(
        id: item.id,
        kind: item.kind,
        name: item.name,
        description: item.description,
        price: price,
      ));
    }
    return items;
  }

  @override
  Future<PurchaseOutcome> buy(String itemId) async {
    await _call();
    final me = _me;
    final item = _item(itemId);

    final int price;
    if (item.kind == ItemKind.lifePlus) {
      final p = Rules.lifePlusPrice(me.maxLives);
      if (p == null) throw const AppFailure(FailureCode.maxLivesReached);
      price = p;
    } else {
      if (me.owned.contains(item.id)) {
        throw const AppFailure(FailureCode.alreadyOwned);
      }
      price = item.basePrice;
    }
    if (me.coins < price) throw const AppFailure(FailureCode.notEnoughCoins);

    // Check + debit + grant happen together (a transaction on the server).
    me.coins -= price;
    if (item.kind == ItemKind.lifePlus) {
      me.maxLives += 1; // applied instantly, not stored in inventory (R-SHOP-7)
    } else {
      me.owned.add(item.id);
    }
    return PurchaseOutcome(coins: me.coins, maxLives: me.maxLives);
  }

  @override
  Future<List<InventoryItem>> inventory() async {
    await _call();
    final me = _me;
    return [
      for (final item in _catalog)
        if (me.owned.contains(item.id))
          InventoryItem(
            id: item.id,
            kind: item.kind,
            name: item.name,
            description: item.description,
            equipped:
                item.id == me.equippedPaddle || item.id == me.equippedBall,
          ),
    ];
  }

  @override
  Future<void> equip(ItemKind kind, String? itemId) async {
    await _call();
    final me = _me;
    if (kind == ItemKind.lifePlus) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    if (itemId != null) {
      final item = _item(itemId);
      if (item.kind != kind || !me.owned.contains(itemId)) {
        throw const AppFailure(FailureCode.notOwned);
      }
    }
    if (kind == ItemKind.paddleSkin) {
      me.equippedPaddle = itemId;
    } else {
      me.equippedBall = itemId;
    }
  }

  // ------------------------------------------------------------ leaderboard

  @override
  Future<Leaderboard> leaderboard() async {
    await _call();
    final me = _me;
    final sorted = _users.values.toList()
      ..sort((a, b) {
        final byScore = b.totalScore.compareTo(a.totalScore);
        return byScore != 0
            ? byScore
            : Validators.normalizeUsername(a.username)
                .compareTo(Validators.normalizeUsername(b.username));
      });

    // Competition ranking (1, 2, 2, 4): rank = 1 + number of players
    // with a strictly higher score. Same as SQL rank().
    int rankOf(_UserRecord u) =>
        1 + _users.values.where((o) => o.totalScore > u.totalScore).length;

    LeaderboardEntry entry(_UserRecord u) => LeaderboardEntry(
          rank: rankOf(u),
          username: u.username,
          totalScore: u.totalScore,
        );

    return Leaderboard(
      top: sorted.take(10).map(entry).toList(growable: false),
      me: entry(me),
    );
  }

  // ------------------------------------------------------------------- seed

  void _seed(String password) {
    // name, stages completed, score per stage, coins, extra lives, skins
    const players = <(String, int, int, int, int, List<String>)>[
      ('toto', 10, 5000, 4200, 3, ['paddle_neon', 'ball_pixel']),
      ('Simon', 10, 4800, 1200, 2, ['ball_fire']),
      ('Nibel', 10, 4600, 300, 1, []),
      ('huchuch', 9, 4400, 2500, 1, ['paddle_wood']),
      ('Kali', 8, 4700, 900, 0, []),
      ('Ombrelle', 8, 4000, 3100, 2, ['paddle_wood', 'ball_fire']),
      ('Omega', 7, 4000, 150, 0, []),
      ('Nat', 6, 3400, 2200, 1, []),
      ('puk', 5, 3500, 40, 0, ['ball_pixel']),
      ('Gaspacho', 5, 3100, 1700, 0, []),
      ('tie1', 4, 2500, 600, 0, []), // tie1 and tie2 share a rank
      ('tie2', 4, 2500, 600, 0, []),
      ('Marta', 3, 2200, 450, 0, []),
      ('Jordi', 3, 1800, 5200, 0, []),
      ('sanna', 2, 2000, 2940, 1, ['paddle_wood']),
      ('Pau', 2, 900, 120, 0, []),
      ('Laia', 1, 800, 60, 0, []),
      ('newbie1', 0, 0, 0, 0, []),
      ('newbie2', 0, 0, 0, 0, []),
      ('newbie3', 0, 0, 0, 0, []),
    ];

    for (final (name, stages, perStage, coins, extraLives, skins) in players) {
      final id = 'fake-${_nextId++}';
      final user = _UserRecord(
        id: id,
        email: '${name.toLowerCase()}@peacebreak.test',
        username: name,
        password: password,
      )
        ..coins = coins
        ..maxLives = Rules.baseLives + extraLives;
      for (var s = 1; s <= stages; s++) {
        user.best[s] = perStage;
      }
      user.totalScore = stages * perStage;
      user.owned.addAll(skins);
      for (final skin in skins) {
        if (_item(skin).kind == ItemKind.paddleSkin) {
          user.equippedPaddle ??= skin;
        } else {
          user.equippedBall ??= skin;
        }
      }
      _users[id] = user;
    }
  }
}
