// The whole brick-breaker world as plain Dart: no Flutter, no Flame.
//
// Flame only calls step(dt) 60 times per second and draws what is here
// (see peace_break_game.dart). Keeping the rules apart from the drawing means
// the physics can be tested with `flutter test`, no phone needed
// (test/sim_test.dart). Walkthrough: docs/06-razbor-m1.md.
//
// Coordinates are logical pixels of the game area: (0, 0) is the top-left
// corner, x grows to the right, y grows DOWN (like on any screen).

import 'dart:math' as math;

import '../domain/stage_config.dart';

/// Axis-aligned rectangle. Our own tiny type so this file needs no Flutter.
class Box {
  const Box(this.left, this.top, this.width, this.height);

  final double left;
  final double top;
  final double width;
  final double height;

  double get right => left + width;
  double get bottom => top + height;
  double get centerX => left + width / 2;

  bool overlaps(Box o) =>
      left < o.right && right > o.left && top < o.bottom && bottom > o.top;
}

/// Capsules that fall from destroyed bricks (docs/04 §3).
enum PowerUp {
  extraLife(isGood: true, weight: 2),
  widePaddle(isGood: true, weight: 3),
  narrowPaddle(isGood: false, weight: 3),
  fastBall(isGood: false, weight: 3),
  slowBall(isGood: true, weight: 2),
  fireBall(isGood: true, weight: 1),
  invertControls(isGood: false, weight: 2),
  ghostBall(isGood: false, weight: 2);

  const PowerUp({required this.isGood, required this.weight});

  final bool isGood;

  /// Relative drop probability.
  final int weight;
}

/// Effects in the same slot replace each other: catching "narrow" while
/// "wide" is active cancels "wide" (docs/04 §3, stacking rules).
enum EffectSlot { paddleSize, ballSpeed, fire, invert, ghost }

EffectSlot? slotOf(PowerUp p) => switch (p) {
      PowerUp.extraLife => null, // instant, not timed
      PowerUp.widePaddle || PowerUp.narrowPaddle => EffectSlot.paddleSize,
      PowerUp.fastBall || PowerUp.slowBall => EffectSlot.ballSpeed,
      PowerUp.fireBall => EffectSlot.fire,
      PowerUp.invertControls => EffectSlot.invert,
      PowerUp.ghostBall => EffectSlot.ghost,
    };

/// All the magic numbers in one place, so tuning the feel of the game
/// never means hunting through the logic.
abstract final class Tuning {
  static const double brickTopMargin = 24;
  static const double sideMargin = 8;
  static const double brickGap = 4;

  static const double paddleBottomOffset = 56;
  static const double paddleHeight = 14;
  static const double paddleWidthFraction = 0.24; // of the game width

  static const double ballRadius = 8;

  /// Base ball speed = this fraction of the game HEIGHT per second, so the
  /// game feels the same on a small and on a big phone.
  static const double ballSpeedFraction = 0.55;

  static const double capsuleSpeedFraction = 0.22;
  static const double capsuleWidth = 36;
  static const double capsuleHeight = 18;

  /// Hitting the paddle edge sends the ball at most 60° from vertical.
  static const double maxBounceAngle = 60 * math.pi / 180;

  /// Never let the ball fly almost horizontally (endless wall ping-pong).
  static const double minVerticalShare = 0.3;

  /// After a lag (or returning from background) never simulate a huge jump.
  static const double maxDt = 1 / 30;

  static const Map<PowerUp, double> duration = {
    PowerUp.widePaddle: 10,
    PowerUp.narrowPaddle: 10,
    PowerUp.fastBall: 8,
    PowerUp.slowBall: 8,
    PowerUp.fireBall: 6,
    PowerUp.invertControls: 6,
    PowerUp.ghostBall: 6,
  };

  static const Map<PowerUp, double> multiplier = {
    PowerUp.widePaddle: 1.5,
    PowerUp.narrowPaddle: 0.6,
    PowerUp.fastBall: 1.4,
    PowerUp.slowBall: 0.7,
  };
}

class Brick {
  Brick({required this.row, required this.col, required this.hp})
      : maxHp = hp;

  final int row;
  final int col;

  /// Initial hit points: decides score, coins and the "type" (docs/04 §2).
  final int maxHp;
  int hp;
  Box box = const Box(0, 0, 0, 0);

  bool get alive => hp > 0;
}

class Capsule {
  Capsule(this.type, this.x, this.y);

  final PowerUp type;
  double x; // center
  double y; // center

  Box get box => Box(
        x - Tuning.capsuleWidth / 2,
        y - Tuning.capsuleHeight / 2,
        Tuning.capsuleWidth,
        Tuning.capsuleHeight,
      );
}

class ActiveEffect {
  ActiveEffect(this.type, this.remaining);

  final PowerUp type;
  double remaining; // seconds
}

enum SimPhase {
  /// Ball sits on the paddle and waits for a tap.
  ready,
  playing,
  won,
  lost,
}

class BreakoutSim {
  BreakoutSim({
    required this.config,
    required int lives,
    required double width,
    required double height,
    math.Random? random,
  })  : _lives = lives,
        _width = width,
        _height = height,
        _random = random ?? math.Random() {
    for (final (row, cells) in config.grid.indexed) {
      for (final (col, hp) in cells.indexed) {
        if (hp > 0) bricks.add(Brick(row: row, col: col, hp: hp));
      }
    }
    paddleX = width / 2;
    _layoutBricks();
    _stickBall();
  }

  final StageConfig config;
  final math.Random _random;

  double _width;
  double _height;
  double get width => _width;
  double get height => _height;

  final List<Brick> bricks = [];
  final List<Capsule> capsules = [];
  final Map<EffectSlot, ActiveEffect> _effects = {};

  SimPhase phase = SimPhase.ready;
  bool paused = false;

  int _lives;
  int get lives => _lives;
  int score = 0;
  int coins = 0;

  /// Seconds since start; used for blinking effects when drawing.
  double elapsed = 0;

  double paddleX = 0; // center
  double ballX = 0;
  double ballY = 0;
  double vx = 0;
  double vy = 0;

  // ------------------------------------------------------------ derived

  Iterable<ActiveEffect> get activeEffects => _effects.values;

  bool has(PowerUp p) => _effects[slotOf(p)]?.type == p;

  double _mult(EffectSlot slot) {
    final type = _effects[slot]?.type;
    return type == null ? 1 : Tuning.multiplier[type] ?? 1;
  }

  double get paddleWidth =>
      _width * Tuning.paddleWidthFraction * _mult(EffectSlot.paddleSize);

  /// Top edge of the paddle.
  double get paddleY => _height - Tuning.paddleBottomOffset;

  Box get paddleBox => Box(
      paddleX - paddleWidth / 2, paddleY, paddleWidth, Tuning.paddleHeight);

  double get ballSpeed =>
      _height *
      Tuning.ballSpeedFraction *
      config.ballSpeed *
      _mult(EffectSlot.ballSpeed);

  int get bricksLeft => bricks.where((b) => b.alive).length;

  bool get isOver => phase == SimPhase.won || phase == SimPhase.lost;

  // ------------------------------------------------------------- input

  /// Finger at [x] (game coordinates). The paddle jumps there directly:
  /// on a touch screen that feels better than "accelerating" toward it.
  void movePaddleTo(double x) {
    if (paused || isOver) return;
    final target = has(PowerUp.invertControls) ? _width - x : x;
    paddleX = _clampPaddle(target);
    if (phase == SimPhase.ready) _stickBall();
  }

  void launch() {
    if (paused || phase != SimPhase.ready) return;
    phase = SimPhase.playing;
    // Slightly random angle so two launches are never identical.
    final angle = (_random.nextDouble() - 0.5) * 0.5;
    vx = ballSpeed * math.sin(angle);
    vy = -ballSpeed * math.cos(angle);
  }

  // --------------------------------------------------------------- tick

  void step(double dt) {
    if (paused || isOver) return;
    final t = math.min(dt, Tuning.maxDt);
    elapsed += t;
    _tickEffects(t);
    _moveCapsules(t);
    if (phase == SimPhase.ready) {
      _stickBall();
      return;
    }
    _normalizeVelocity();

    // Sub-stepping: move the ball in small pieces (at most half a radius)
    // so a fast ball can never jump over a thin brick ("tunneling").
    final distance = ballSpeed * t;
    final steps = math.max(1, (distance / (Tuning.ballRadius * 0.5)).ceil());
    final sub = t / steps;
    for (var i = 0; i < steps && phase == SimPhase.playing; i++) {
      _moveBall(sub);
    }
  }

  void resize(double width, double height) {
    if (width <= 0 || height <= 0) return;
    final sx = width / _width;
    final sy = height / _height;
    _width = width;
    _height = height;
    paddleX = _clampPaddle(paddleX * sx);
    ballX *= sx;
    ballY *= sy;
    for (final c in capsules) {
      c
        ..x *= sx
        ..y *= sy;
    }
    _layoutBricks();
    if (phase == SimPhase.ready) _stickBall();
  }

  /// Applies a caught capsule. Public so tests can trigger effects directly.
  void applyPowerUp(PowerUp p) {
    final slot = slotOf(p);
    if (slot == null) {
      _lives++; // extraLife: this stage only, never saved (docs/04 §1)
      return;
    }
    _effects[slot] = ActiveEffect(p, Tuning.duration[p]!);
    paddleX = _clampPaddle(paddleX); // the paddle may have grown
  }

  // ----------------------------------------------------------- internal

  double _clampPaddle(double x) {
    final half = paddleWidth / 2;
    return x.clamp(half, math.max(half, _width - half));
  }

  void _layoutBricks() {
    final cols = config.columns;
    final bw = (_width -
            2 * Tuning.sideMargin -
            (cols - 1) * Tuning.brickGap) /
        cols;
    final bh = (_height * 0.032).clamp(14.0, 26.0);
    for (final b in bricks) {
      b.box = Box(
        Tuning.sideMargin + b.col * (bw + Tuning.brickGap),
        Tuning.brickTopMargin + b.row * (bh + Tuning.brickGap),
        bw,
        bh,
      );
    }
  }

  void _stickBall() {
    ballX = paddleX;
    ballY = paddleY - Tuning.ballRadius - 1;
    vx = 0;
    vy = 0;
  }

  void _tickEffects(double dt) {
    for (final e in _effects.values) {
      e.remaining -= dt;
    }
    _effects.removeWhere((_, e) => e.remaining <= 0);
    paddleX = _clampPaddle(paddleX); // the paddle may have shrunk back
  }

  /// Keeps |velocity| equal to the current speed (effects change it) and
  /// the angle not too flat.
  void _normalizeVelocity() {
    final speed = ballSpeed;
    final len = math.sqrt(vx * vx + vy * vy);
    if (len == 0) {
      vy = -speed;
      return;
    }
    vx = vx / len * speed;
    vy = vy / len * speed;
    final minVy = speed * Tuning.minVerticalShare;
    if (vy.abs() < minVy) {
      vy = vy < 0 ? -minVy : minVy;
      final vxAbs = math.sqrt(speed * speed - vy * vy);
      vx = vx < 0 ? -vxAbs : vxAbs;
    }
  }

  void _moveBall(double dt) {
    const r = Tuning.ballRadius;
    ballX += vx * dt;
    ballY += vy * dt;

    // Walls: left, right, top. "abs" forces the direction instead of just
    // flipping it, so a ball that is still overlapping never gets stuck.
    if (ballX - r < 0) {
      ballX = r;
      vx = vx.abs();
    } else if (ballX + r > _width) {
      ballX = _width - r;
      vx = -vx.abs();
    }
    if (ballY - r < 0) {
      ballY = r;
      vy = vy.abs();
    }

    // Paddle: only when falling, and only if the ball is not already below.
    final p = paddleBox;
    if (vy > 0 &&
        ballY + r >= p.top &&
        ballY - r <= p.bottom &&
        ballX + r >= p.left &&
        ballX - r <= p.right) {
      ballY = p.top - r;
      // Where it hit decides the angle: center = straight up,
      // edges = up to 60°. This is what gives the player control.
      final offset = ((ballX - paddleX) / (p.width / 2)).clamp(-1.0, 1.0);
      final angle = offset * Tuning.maxBounceAngle;
      vx = ballSpeed * math.sin(angle);
      vy = -ballSpeed * math.cos(angle);
    }

    _hitBricks();

    if (ballY - r > _height) _loseLife();
  }

  void _hitBricks() {
    const r = Tuning.ballRadius;
    final fire = has(PowerUp.fireBall);
    for (final b in bricks) {
      if (!b.alive) continue;
      final box = b.box;
      // Closest point of the rectangle to the ball center.
      final cx = ballX.clamp(box.left, box.right);
      final cy = ballY.clamp(box.top, box.bottom);
      final dx = ballX - cx;
      final dy = ballY - cy;
      if (dx * dx + dy * dy > r * r) continue;

      if (fire) {
        _damage(b, kill: true); // passes through, keeps its direction
        if (phase != SimPhase.playing) return;
        continue;
      }

      // Bounce on the side we hit: more horizontal distance = side hit.
      if (dx.abs() > dy.abs()) {
        vx = dx > 0 ? vx.abs() : -vx.abs();
        ballX = dx > 0 ? box.right + r : box.left - r;
      } else if (dy != 0) {
        vy = dy > 0 ? vy.abs() : -vy.abs();
        ballY = dy > 0 ? box.bottom + r : box.top - r;
      } else {
        vy = -vy; // center inside the brick: just turn around
      }
      _damage(b);
      return; // one brick per sub-step
    }
  }

  void _damage(Brick b, {bool kill = false}) {
    b.hp = kill ? 0 : b.hp - 1;
    if (b.alive) return;
    score += BrickValues.score[b.maxHp]!;
    coins += BrickValues.coins[b.maxHp]!;
    _maybeDrop(b);
    if (bricksLeft == 0) {
      phase = SimPhase.won;
      capsules.clear();
    }
  }

  void _maybeDrop(Brick b) {
    if (_random.nextDouble() >= config.powerUpChance) return;
    final total = PowerUp.values.fold<int>(0, (s, p) => s + p.weight);
    var roll = _random.nextInt(total);
    for (final p in PowerUp.values) {
      roll -= p.weight;
      if (roll < 0) {
        capsules.add(Capsule(p, b.box.centerX, b.box.bottom));
        return;
      }
    }
  }

  void _moveCapsules(double dt) {
    final speed = _height * Tuning.capsuleSpeedFraction;
    final paddle = paddleBox;
    capsules.removeWhere((c) {
      c.y += speed * dt;
      if (c.box.overlaps(paddle)) {
        applyPowerUp(c.type);
        return true;
      }
      return c.y - Tuning.capsuleHeight > _height;
    });
  }

  void _loseLife() {
    _lives--;
    _effects.clear(); // docs/04 §3: losing a life removes all effects
    capsules.clear();
    if (_lives <= 0) {
      _lives = 0;
      phase = SimPhase.lost;
      return;
    }
    phase = SimPhase.ready;
    paddleX = _clampPaddle(paddleX);
    _stickBall();
  }
}
