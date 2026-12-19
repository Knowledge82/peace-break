// Stage description loaded from assets/stages/stage_NN.json.
// Format and difficulty curve: docs/04-pravila-igry.md §8.

/// Brick hit points -> score and coins on destruction (docs/04 §2).
/// Keep in sync with the backend `stages.max_score` / `max_coins`
/// (they are generated from these files by a script, never typed by hand).
abstract final class BrickValues {
  static const Map<int, int> score = {1: 100, 2: 250, 3: 500};
  static const Map<int, int> coins = {1: 5, 2: 15, 3: 30};
  static const int maxHitPoints = 3;
}

class StageConfig {
  StageConfig._({
    required this.id,
    required this.name,
    required this.ballSpeed,
    required this.powerUpChance,
    required this.grid,
  });

  final int id;
  final String name;

  /// Multiplier of the base ball speed (1.0 = base).
  final double ballSpeed;

  /// Probability (0..1) that a destroyed brick drops a capsule.
  final double powerUpChance;

  /// Hit points per cell, rows top to bottom. 0 = empty cell.
  final List<List<int>> grid;

  int get rows => grid.length;
  int get columns => grid.first.length;

  Iterable<int> get _bricks => grid.expand((row) => row).where((hp) => hp > 0);

  int get brickCount => _bricks.length;

  /// Highest score reachable on this stage (all bricks destroyed).
  int get maxScore =>
      _bricks.fold(0, (sum, hp) => sum + BrickValues.score[hp]!);

  int get maxCoins =>
      _bricks.fold(0, (sum, hp) => sum + BrickValues.coins[hp]!);

  /// Parses and validates. Throws [FormatException] with a readable message:
  /// a broken level file must fail loudly in development, not crash mid-game.
  factory StageConfig.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final name = json['name'];
    final rawGrid = json['grid'];
    if (id is! int || id < 1) {
      throw const FormatException('stage: "id" must be a positive int');
    }
    if (name is! String || name.trim().isEmpty) {
      throw FormatException('stage $id: "name" is required');
    }
    if (rawGrid is! List<dynamic> || rawGrid.isEmpty) {
      throw FormatException('stage $id: "grid" must be a non-empty list');
    }

    final rows = <List<int>>[];
    for (final (index, line) in rawGrid.indexed) {
      if (line is! String || line.isEmpty) {
        throw FormatException('stage $id: grid row $index is not a string');
      }
      final cells = <int>[];
      for (final char in line.split('')) {
        if (char == '.') {
          cells.add(0);
          continue;
        }
        final hp = int.tryParse(char);
        if (hp == null || hp < 1 || hp > BrickValues.maxHitPoints) {
          throw FormatException('stage $id: bad cell "$char" in row $index');
        }
        cells.add(hp);
      }
      if (rows.isNotEmpty && cells.length != rows.first.length) {
        throw FormatException('stage $id: row $index has a different width');
      }
      rows.add(List.unmodifiable(cells));
    }

    final config = StageConfig._(
      id: id,
      name: name,
      ballSpeed: (json['ballSpeed'] as num?)?.toDouble() ?? 1.0,
      powerUpChance: (json['powerUpChance'] as num?)?.toDouble() ?? 0.15,
      grid: List.unmodifiable(rows),
    );
    if (config.brickCount == 0) {
      throw FormatException('stage $id: no bricks — the stage could never be won');
    }
    if (config.powerUpChance < 0 || config.powerUpChance > 1) {
      throw FormatException('stage $id: powerUpChance must be in [0, 1]');
    }
    if (config.ballSpeed <= 0) {
      throw FormatException('stage $id: ballSpeed must be > 0');
    }
    return config;
  }
}
