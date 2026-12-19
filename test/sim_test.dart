// Physics and rules of the game, without a phone (docs/06).

import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:peace_break/domain/stage_config.dart';
import 'package:peace_break/game/sim.dart';

const _w = 400.0;
const _h = 800.0;
const _frame = 1 / 60;

BreakoutSim makeSim(List<String> grid, {int lives = 3, double chance = 0}) {
  final config = StageConfig.fromJson({
    'id': 1,
    'name': 'Test',
    'powerUpChance': chance,
    'grid': grid,
  });
  return BreakoutSim(
    config: config,
    lives: lives,
    width: _w,
    height: _h,
    random: math.Random(42), // same "random" every run
  );
}

/// Runs frames until [done] or [maxFrames]; returns frames used.
int runUntil(BreakoutSim sim, bool Function() done, {int maxFrames = 2000}) {
  for (var i = 0; i < maxFrames; i++) {
    if (done()) return i;
    sim.step(_frame);
  }
  fail('condition not reached in $maxFrames frames');
}

void main() {
  test('ball waits on the paddle until launch', () {
    final sim = makeSim(['1']);
    sim.step(_frame);
    expect(sim.phase, SimPhase.ready);
    expect(sim.ballX, sim.paddleX);
    sim.movePaddleTo(100);
    expect(sim.ballX, 100); // follows the paddle
  });

  test('breaking the only brick wins the stage with its score (R-STG-12)', () {
    final sim = makeSim(['1'])..launch();
    runUntil(sim, () => sim.isOver);
    expect(sim.phase, SimPhase.won);
    expect(sim.score, BrickValues.score[1]);
    expect(sim.coins, BrickValues.coins[1]);
  });

  test('a 2-hit brick needs two hits and pays only when destroyed', () {
    final sim = makeSim(['2'])..launch();
    final brick = sim.bricks.single;
    runUntil(sim, () => brick.hp == 1);
    expect(sim.score, 0);
    expect(sim.phase, SimPhase.playing);
  });

  test('ball bounces up from the paddle', () {
    final sim = makeSim(['1'])..launch();
    sim
      ..ballX = sim.paddleX
      ..ballY = sim.paddleY - 40
      ..vx = 0
      ..vy = sim.ballSpeed;
    runUntil(sim, () => sim.vy < 0, maxFrames: 60);
    expect(sim.lives, 3);
  });

  test('paddle edge sends the ball sideways, center sends it up', () {
    final sim = makeSim(['1'])..launch();
    sim
      ..ballX = sim.paddleX + sim.paddleWidth / 2 - 1 // right edge
      ..ballY = sim.paddleY - 20
      ..vx = 0
      ..vy = sim.ballSpeed;
    runUntil(sim, () => sim.vy < 0, maxFrames: 60);
    expect(sim.vx, greaterThan(0));
  });

  test('missing the ball costs a life, losing all lives loses (R-STG-6)', () {
    final sim = makeSim(['1'], lives: 2)..launch();
    void dropBall() {
      sim.launch();
      sim
        ..ballX = 20 // far from the centered paddle
        ..ballY = _h - 20
        ..vx = 0
        ..vy = sim.ballSpeed;
    }

    dropBall();
    runUntil(sim, () => sim.lives == 1, maxFrames: 120);
    expect(sim.phase, SimPhase.ready); // ball back on the paddle
    dropBall();
    runUntil(sim, () => sim.isOver, maxFrames: 120);
    expect(sim.phase, SimPhase.lost);
    expect(sim.lives, 0);
  });

  group('power-ups (R-STG-7, docs/04 §3)', () {
    test('extra life adds a life for this stage', () {
      final sim = makeSim(['1'])..applyPowerUp(PowerUp.extraLife);
      expect(sim.lives, 4);
    });

    test('wide then narrow: the last one wins, and it expires', () {
      final sim = makeSim(['1']);
      final base = sim.paddleWidth;
      sim.applyPowerUp(PowerUp.widePaddle);
      expect(sim.paddleWidth, closeTo(base * 1.5, 0.001));
      sim.applyPowerUp(PowerUp.narrowPaddle);
      expect(sim.paddleWidth, closeTo(base * 0.6, 0.001));
      expect(sim.has(PowerUp.widePaddle), isFalse);
      for (var t = 0.0; t < 10.5; t += _frame) {
        sim.step(_frame);
      }
      expect(sim.paddleWidth, closeTo(base, 0.001));
    });

    test('catching the same effect again restarts the timer', () {
      final sim = makeSim(['1'])..applyPowerUp(PowerUp.fastBall);
      for (var i = 0; i < 300; i++) {
        sim.step(_frame); // 5 s
      }
      sim.applyPowerUp(PowerUp.fastBall);
      expect(sim.activeEffects.single.remaining, Tuning.duration[PowerUp.fastBall]);
    });

    test('fast ball is faster', () {
      final sim = makeSim(['1']);
      final base = sim.ballSpeed;
      sim.applyPowerUp(PowerUp.fastBall);
      expect(sim.ballSpeed, closeTo(base * 1.4, 0.001));
    });

    test('inverted controls mirror the finger', () {
      final sim = makeSim(['1'])..applyPowerUp(PowerUp.invertControls);
      sim.movePaddleTo(120);
      expect(sim.paddleX, _w - 120);
    });

    test('losing a life clears all effects', () {
      final sim = makeSim(['1'])..launch();
      sim.applyPowerUp(PowerUp.widePaddle);
      sim
        ..ballX = 5
        ..ballY = _h - 20
        ..vx = 0
        ..vy = sim.ballSpeed;
      runUntil(sim, () => sim.lives == 2, maxFrames: 120);
      expect(sim.activeEffects, isEmpty);
    });

    test('fire ball destroys a 3-hit brick in one pass', () {
      final sim = makeSim(['3'])..launch();
      sim.applyPowerUp(PowerUp.fireBall);
      runUntil(sim, () => sim.isOver);
      expect(sim.phase, SimPhase.won);
      expect(sim.score, BrickValues.score[3]);
    });

    test('capsules drop and the paddle catches them', () {
      // Every destroyed brick drops something (chance = 1).
      final sim = makeSim(['1', '1'], chance: 1, lives: 3);
      sim.launch();
      runUntil(sim, () => sim.capsules.isNotEmpty);
      final capsule = sim.capsules.first;
      sim.movePaddleTo(capsule.x);
      // Keep the ball busy far from the bottom while we wait for the capsule.
      runUntil(
        sim,
        () {
          sim.ballY = 200;
          return sim.capsules.isEmpty;
        },
        maxFrames: 600,
      );
      expect(
        capsule.type == PowerUp.extraLife
            ? sim.lives == 4
            : sim.activeEffects.isNotEmpty,
        isTrue,
      );
    });
  });

  test('pause freezes everything', () {
    final sim = makeSim(['1'])..launch();
    final y = sim.ballY;
    sim.paused = true;
    sim.step(_frame);
    expect(sim.ballY, y);
  });

  test('huge dt (app back from background) is clamped', () {
    final sim = makeSim(['1'])..launch();
    final y = sim.ballY;
    sim.step(5); // 5 seconds in one frame
    expect(y - sim.ballY, lessThanOrEqualTo(sim.ballSpeed * Tuning.maxDt + 1));
  });

  test('resize keeps proportions', () {
    final sim = makeSim(['1']);
    sim.movePaddleTo(100);
    sim.resize(_w * 2, _h);
    expect(sim.paddleX, 200);
    expect(sim.bricks.single.box.width, greaterThan(_w));
  });
}
