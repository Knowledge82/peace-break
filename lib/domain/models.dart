// Domain models shared by every layer.
//
// Pure Dart: no Flutter, no Supabase. All classes are immutable; to "change"
// something, create a new instance with copyWith. See docs/03-arkhitektura.md.

/// Kinds of items sold in the shop (R-SHOP-5).
enum ItemKind {
  lifePlus('life_plus'),
  paddleSkin('paddle_skin'),
  ballSkin('ball_skin');

  const ItemKind(this.wire);

  /// Value used in the database / JSON (see docs/es/contrato-backend.md).
  final String wire;

  static ItemKind fromWire(String value) => ItemKind.values.firstWhere(
        (k) => k.wire == value,
        orElse: () => throw FormatException('Unknown item kind: $value'),
      );
}

/// The logged-in player as the menu needs it (R-MENU-1, R-MENU-2).
class Profile {
  const Profile({
    required this.id,
    required this.username,
    required this.email,
    required this.coins,
    required this.maxLives,
    required this.totalScore,
    required this.nextStage,
    this.equippedPaddle,
    this.equippedBall,
  });

  final String id;
  final String username;
  final String email;
  final int coins;
  final int maxLives;
  final int totalScore;

  /// Next playable stage (1..stageCount). Computed by the backend.
  final int nextStage;

  /// Item ids, or null for the default look.
  final String? equippedPaddle;
  final String? equippedBall;

  /// Sentinel so copyWith can tell "not passed" from "set to null".
  static const Object _keep = Object();

  Profile copyWith({
    String? username,
    int? coins,
    int? maxLives,
    int? totalScore,
    int? nextStage,
    Object? equippedPaddle = _keep,
    Object? equippedBall = _keep,
  }) {
    return Profile(
      id: id,
      username: username ?? this.username,
      email: email,
      coins: coins ?? this.coins,
      maxLives: maxLives ?? this.maxLives,
      totalScore: totalScore ?? this.totalScore,
      nextStage: nextStage ?? this.nextStage,
      equippedPaddle: identical(equippedPaddle, _keep)
          ? this.equippedPaddle
          : equippedPaddle as String?,
      equippedBall: identical(equippedBall, _keep)
          ? this.equippedBall
          : equippedBall as String?,
    );
  }

  factory Profile.fromJson(Map<String, dynamic> json) => Profile(
        id: json['id'] as String,
        username: json['username'] as String,
        email: json['email'] as String,
        coins: json['coins'] as int,
        maxLives: json['max_lives'] as int,
        totalScore: json['total_score'] as int,
        nextStage: json['next_stage'] as int,
        equippedPaddle: json['equipped_paddle'] as String?,
        equippedBall: json['equipped_ball'] as String?,
      );

  /// What the game needs from the profile (ADR-004).
  Loadout get loadout => Loadout(
        paddleSkin: equippedPaddle,
        ballSkin: equippedBall,
        maxLives: maxLives,
      );
}

/// Best result of the player on one completed stage (R-DONE-1).
class StageProgress {
  const StageProgress({
    required this.stageId,
    required this.name,
    required this.bestScore,
  });

  final int stageId;
  final String name;
  final int bestScore;

  factory StageProgress.fromJson(Map<String, dynamic> json) => StageProgress(
        stageId: json['stage_id'] as int,
        name: json['name'] as String,
        bestScore: json['best_score'] as int,
      );
}

/// An item as shown in the shop, with its *effective* price (R-SHOP-2).
class ShopItem {
  const ShopItem({
    required this.id,
    required this.kind,
    required this.name,
    required this.description,
    required this.price,
  });

  final String id;
  final ItemKind kind;
  final String name;
  final String description;
  final int price;

  factory ShopItem.fromJson(Map<String, dynamic> json) => ShopItem(
        id: json['id'] as String,
        kind: ItemKind.fromWire(json['kind'] as String),
        name: json['name'] as String,
        description: json['description'] as String,
        price: json['price'] as int,
      );
}

/// An owned skin as shown in the inventory (R-INV-1, R-INV-3).
class InventoryItem {
  const InventoryItem({
    required this.id,
    required this.kind,
    required this.name,
    required this.description,
    required this.equipped,
  });

  final String id;
  final ItemKind kind;
  final String name;
  final String description;
  final bool equipped;

  factory InventoryItem.fromJson(Map<String, dynamic> json) => InventoryItem(
        id: json['id'] as String,
        kind: ItemKind.fromWire(json['kind'] as String),
        name: json['name'] as String,
        description: json['description'] as String,
        equipped: json['equipped'] as bool,
      );
}

/// Result of a purchase (R-SHOP-4, R-SHOP-7).
class PurchaseOutcome {
  const PurchaseOutcome({required this.coins, required this.maxLives});

  final int coins;
  final int maxLives;

  factory PurchaseOutcome.fromJson(Map<String, dynamic> json) =>
      PurchaseOutcome(
        coins: json['coins'] as int,
        maxLives: json['max_lives'] as int,
      );
}

/// One row of the leaderboard (R-LB-1).
class LeaderboardEntry {
  const LeaderboardEntry({
    required this.rank,
    required this.username,
    required this.totalScore,
  });

  final int rank;
  final String username;
  final int totalScore;

  factory LeaderboardEntry.fromJson(Map<String, dynamic> json) =>
      LeaderboardEntry(
        rank: json['rank'] as int,
        username: json['username'] as String,
        totalScore: json['total_score'] as int,
      );
}

/// Top 10 plus the current player's own row (R-LB-1, R-LB-2).
class Leaderboard {
  const Leaderboard({required this.top, required this.me});

  final List<LeaderboardEntry> top;
  final LeaderboardEntry me;

  factory Leaderboard.fromJson(Map<String, dynamic> json) => Leaderboard(
        top: (json['top'] as List<dynamic>)
            .map((e) => LeaderboardEntry.fromJson(e as Map<String, dynamic>))
            .toList(growable: false),
        me: LeaderboardEntry.fromJson(json['me'] as Map<String, dynamic>),
      );
}

/// What the player brings into a stage (ADR-004): input of the game.
class Loadout {
  const Loadout({this.paddleSkin, this.ballSkin, required this.maxLives});

  final String? paddleSkin;
  final String? ballSkin;
  final int maxLives;
}

/// What the game returns when a stage ends (ADR-004): output of the game.
class StageResult {
  const StageResult({
    required this.attemptId,
    required this.stageId,
    required this.score,
    required this.coins,
    required this.won,
  });

  /// Unique id generated when the stage starts. Lets the backend ignore a
  /// result sent twice (network retry) — see docs/03-arkhitektura.md §4.
  final String attemptId;
  final int stageId;
  final int score;
  final int coins;
  final bool won;
}

/// What the backend answers to a won stage (R-DONE-2, screenshot in IV.5).
class SubmitOutcome {
  const SubmitOutcome({
    required this.previousBest,
    required this.newScore,
    required this.savedBest,
    required this.coinsAdded,
    required this.totalScore,
    required this.coins,
    required this.nextStage,
  });

  /// Null on the first win of this stage.
  final int? previousBest;
  final int newScore;
  final int savedBest;
  final int coinsAdded;
  final int totalScore;
  final int coins;
  final int nextStage;

  bool get isFirstWin => previousBest == null;
  bool get isNewRecord => previousBest == null || newScore > previousBest!;

  factory SubmitOutcome.fromJson(Map<String, dynamic> json) => SubmitOutcome(
        previousBest: json['previous_best'] as int?,
        newScore: json['new_score'] as int,
        savedBest: json['saved_best'] as int,
        coinsAdded: json['coins_added'] as int,
        totalScore: json['total_score'] as int,
        coins: json['coins'] as int,
        nextStage: json['next_stage'] as int,
      );
}
