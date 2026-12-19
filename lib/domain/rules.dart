// Game economy rules (docs/04-pravila-igry.md).
//
// The backend is the source of truth; this file mirrors the same rules for
// the fake backend and for tests. If a rule changes: docs/04 first, then here,
// then the SQL.

abstract final class Rules {
  static const int stageCount = 10;
  static const int baseLives = 3;
  static const int maxLivesCap = 6;
  static const int lifePlusBasePrice = 1500;

  /// Life+ gets more expensive with each purchase: 1500, 3000, 4500.
  /// Returns null when Life+ can no longer be bought.
  static int? lifePlusPrice(int currentMaxLives) {
    if (currentMaxLives >= maxLivesCap) return null;
    return lifePlusBasePrice * (currentMaxLives - (baseLives - 1));
  }

  /// next_stage = highest completed + 1, capped at [stageCount].
  static int nextStage(Iterable<int> completedStageIds) {
    final highest =
        completedStageIds.fold<int>(0, (max, id) => id > max ? id : max);
    return highest >= stageCount ? stageCount : highest + 1;
  }

  /// Applies a *won* stage to the player's state. Pure function: the same
  /// input always gives the same output, which makes it trivial to test.
  static WinApplied applyWin({
    required int? previousBest,
    required int newScore,
    required int coinsEarned,
    required int totalScore,
    required int coins,
  }) {
    final savedBest = previousBest == null
        ? newScore
        : (newScore > previousBest ? newScore : previousBest);
    final scoreDelta = savedBest - (previousBest ?? 0);
    return WinApplied(
      savedBest: savedBest,
      totalScore: totalScore + scoreDelta,
      coins: coins + coinsEarned,
    );
  }
}

class WinApplied {
  const WinApplied({
    required this.savedBest,
    required this.totalScore,
    required this.coins,
  });

  final int savedBest;
  final int totalScore;
  final int coins;
}
