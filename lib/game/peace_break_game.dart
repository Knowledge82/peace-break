// Flame side of the game: drives BreakoutSim and draws it.
//
// Flame gives us two things only: a game loop (update(dt) ~60 times per
// second) and a Canvas to draw on (render). All rules live in sim.dart.
// Touch input does NOT come through Flame: the stage screen wraps GameWidget
// in a Flutter GestureDetector and calls movePaddleTo / launch. That keeps
// this class small and the input testable.
//
// Contract with the outside world (ADR-004): in — StageConfig + Loadout,
// out — `hud` (live numbers for the info bar) and `onFinished`.

import 'dart:math' as math;

import 'package:flame/camera.dart' show World;
import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../domain/models.dart';
import '../domain/stage_config.dart';
import 'sim.dart';

/// What the info bar shows, updated in real time (R-STG-8).
@immutable
class HudState {
  const HudState({
    required this.lives,
    required this.score,
    required this.coins,
    required this.effects,
  });

  final int lives;
  final int score;
  final int coins;
  final Set<PowerUp> effects;

  @override
  bool operator ==(Object other) =>
      other is HudState &&
      other.lives == lives &&
      other.score == score &&
      other.coins == coins &&
      setEquals(other.effects, effects);

  @override
  int get hashCode => Object.hash(lives, score, coins, effects.length);
}

/// How the stage ended. The screen turns it into a StageResult.
class StageOutcome {
  const StageOutcome({
    required this.won,
    required this.score,
    required this.coins,
  });

  final bool won;
  final int score;
  final int coins;
}

// <World>: FlameGame is generic; we draw ourselves and leave its world empty.
class PeaceBreakGame extends FlameGame<World> {
  PeaceBreakGame({
    required this.config,
    required this.loadout,
    required this.onFinished,
    math.Random? random,
  })  : _random = random,
        hud = ValueNotifier(HudState(
          lives: loadout.maxLives,
          score: 0,
          coins: 0,
          effects: const {},
        ));

  final StageConfig config;
  final Loadout loadout;
  final void Function(StageOutcome outcome) onFinished;
  final math.Random? _random;

  /// Listened to by the info bar. ValueNotifier only notifies when the
  /// value is different (==), so the bar rebuilds only on real changes.
  final ValueNotifier<HudState> hud;

  BreakoutSim? _sim;
  bool _reported = false;

  bool get isReady => _sim?.phase == SimPhase.ready;

  // ---------------------------------------------------------------- input

  void movePaddleTo(double x) => _sim?.movePaddleTo(x);

  void launch() => _sim?.launch();

  void setPaused(bool value) {
    _sim?.paused = value;
  }

  // ------------------------------------------------------------ lifecycle

  @override
  Color backgroundColor() => const Color(0xFF14121B);

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    final sim = _sim;
    if (sim == null) {
      _sim = BreakoutSim(
        config: config,
        lives: loadout.maxLives,
        width: size.x,
        height: size.y,
        random: _random,
      );
    } else {
      sim.resize(size.x, size.y);
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    final sim = _sim;
    if (sim == null) return;
    sim.step(dt);
    hud.value = HudState(
      lives: sim.lives,
      score: sim.score,
      coins: sim.coins,
      effects: {for (final e in sim.activeEffects) e.type},
    );
    if (sim.isOver && !_reported) {
      _reported = true; // report exactly once
      onFinished(StageOutcome(
        won: sim.phase == SimPhase.won,
        score: sim.score,
        coins: sim.coins,
      ));
    }
  }

  // ------------------------------------------------------------- drawing

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    final sim = _sim;
    if (sim == null) return;
    for (final b in sim.bricks) {
      if (b.alive) _drawBrick(canvas, b);
    }
    for (final c in sim.capsules) {
      _drawCapsule(canvas, c);
    }
    _drawPaddle(canvas, sim);
    _drawBall(canvas, sim);
    if (sim.phase == SimPhase.ready && !sim.paused) {
      _drawHint(canvas, sim, 'Tap to launch');
    }
  }

  /// Durability is visible (R-STG-5): the color shows the hits LEFT, and a
  /// darker band shows how much of the brick is already broken.
  static const Map<int, Color> _brickColors = {
    1: Color(0xFF7BC67E), // green
    2: Color(0xFFF2B84B), // amber
    3: Color(0xFFE5576B), // red
  };

  void _drawBrick(Canvas canvas, Brick b) {
    final r = RRect.fromRectAndRadius(
      Rect.fromLTWH(b.box.left, b.box.top, b.box.width, b.box.height),
      const Radius.circular(4),
    );
    canvas.drawRRect(r, Paint()..color = _brickColors[b.hp]!);
    if (b.hp < b.maxHp) {
      // cracks: a translucent band proportional to the damage
      final damage = 1 - b.hp / b.maxHp;
      canvas.drawRect(
        Rect.fromLTWH(b.box.left, b.box.top, b.box.width * damage,
            b.box.height),
        Paint()..color = const Color(0x55000000),
      );
    }
    canvas.drawRRect(
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0x33FFFFFF),
    );
  }

  static const Map<PowerUp, String> _capsuleLabels = {
    PowerUp.extraLife: '+1',
    PowerUp.widePaddle: '<->',
    PowerUp.narrowPaddle: '>-<',
    PowerUp.fastBall: '>>',
    PowerUp.slowBall: '<<',
    PowerUp.fireBall: 'F',
    PowerUp.invertControls: '<>',
    PowerUp.ghostBall: '?',
  };

  final Map<PowerUp, TextPainter> _labelCache = {};

  TextPainter _label(PowerUp p) => _labelCache.putIfAbsent(p, () {
        return TextPainter(
          text: TextSpan(
            text: _capsuleLabels[p],
            style: const TextStyle(
              color: Color(0xFF14121B),
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
      });

  void _drawCapsule(Canvas canvas, Capsule c) {
    final b = c.box;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(b.left, b.top, b.width, b.height),
        const Radius.circular(9),
      ),
      Paint()
        ..color = c.type.isGood
            ? const Color(0xFF5FD3A6)
            : const Color(0xFFFF7A7A),
    );
    final tp = _label(c.type);
    tp.paint(canvas, Offset(c.x - tp.width / 2, c.y - tp.height / 2));
  }

  void _drawPaddle(Canvas canvas, BreakoutSim sim) {
    final p = sim.paddleBox;
    final rect = Rect.fromLTWH(p.left, p.top, p.width, p.height);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(7));
    final paint = Paint();
    switch (loadout.paddleSkin) {
      case 'paddle_wood':
        paint.shader = const LinearGradient(
          colors: [Color(0xFFB07A47), Color(0xFF7A4E2A)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(rect);
      case 'paddle_neon':
        canvas.drawRRect(
          rrect.inflate(3),
          Paint()
            ..color = const Color(0x8800E5FF)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
        );
        paint.color = const Color(0xFF7CF6FF);
      default:
        paint.color = const Color(0xFFB9A8E8);
    }
    canvas.drawRRect(rrect, paint);
  }

  void _drawBall(Canvas canvas, BreakoutSim sim) {
    var alpha = 1.0;
    if (sim.has(PowerUp.ghostBall)) {
      // blinks between almost invisible and half visible
      alpha = 0.15 + 0.35 * (0.5 + 0.5 * math.sin(sim.elapsed * 10));
    }
    final center = Offset(sim.ballX, sim.ballY);
    const r = Tuning.ballRadius;
    final fire = sim.has(PowerUp.fireBall);

    final Color color;
    switch (loadout.ballSkin) {
      case 'ball_fire':
        color = const Color(0xFFFF8A3D);
        canvas.drawCircle(
          Offset(sim.ballX - sim.vx * 0.02, sim.ballY - sim.vy * 0.02),
          r * 0.8,
          Paint()..color = const Color(0x66FF5A1F).withValues(alpha: 0.4 * alpha),
        );
      case 'ball_pixel':
        color = const Color(0xFFEDEDED);
        canvas.drawRect(
          Rect.fromCenter(center: center, width: r * 2, height: r * 2),
          Paint()..color = color.withValues(alpha: alpha),
        );
        if (fire) _drawFireGlow(canvas, center, alpha);
        return;
      default:
        color = const Color(0xFFFFFFFF);
    }
    if (fire) _drawFireGlow(canvas, center, alpha);
    canvas.drawCircle(center, r, Paint()..color = color.withValues(alpha: alpha));
  }

  void _drawFireGlow(Canvas canvas, Offset center, double alpha) {
    canvas.drawCircle(
      center,
      Tuning.ballRadius * 1.8,
      Paint()
        ..color = const Color(0xFFFF4D00).withValues(alpha: 0.5 * alpha)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
  }

  TextPainter? _hintPainter;

  void _drawHint(Canvas canvas, BreakoutSim sim, String text) {
    final tp = _hintPainter ??= TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(color: Color(0x99FFFFFF), fontSize: 14),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(
      canvas,
      Offset(sim.width / 2 - tp.width / 2, sim.paddleY - 60),
    );
  }
}
