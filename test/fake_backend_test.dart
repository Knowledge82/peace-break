// These scenarios ARE the spec of docs/04. When the Supabase implementation
// exists, the same scenarios must pass against it too.

import 'package:flutter_test/flutter_test.dart';
import 'package:peace_break/data/fake/fake_backend.dart';
import 'package:peace_break/data/repositories.dart';
import 'package:peace_break/domain/models.dart';

const _pass = 'Test1234!';

StageResult win(int stage, int score, int coins, String attempt) => StageResult(
      attemptId: attempt,
      stageId: stage,
      score: score,
      coins: coins,
      won: true,
    );

Matcher failsWith(FailureCode code) =>
    throwsA(isA<AppFailure>().having((f) => f.code, 'code', code));

void main() {
  late FakeBackend api;

  setUp(() async {
    api = FakeBackend();
    await api.register(email: 'v@x.com', username: 'Valera', password: _pass);
    await api.login(identifier: 'valera', password: _pass);
  });

  group('auth', () {
    test('login by username (any case) or by email (R-AUTH-8)', () async {
      await api.logout();
      expect((await api.login(identifier: 'VALERA', password: _pass)).username,
          'Valera');
      await api.logout();
      expect((await api.login(identifier: 'V@X.com', password: _pass)).email,
          'v@x.com');
    });

    test('unknown user and wrong password give the SAME error', () async {
      await expectLater(api.login(identifier: 'ghost', password: _pass),
          failsWith(FailureCode.invalidCredentials));
      await expectLater(api.login(identifier: 'valera', password: 'Wrong123!'),
          failsWith(FailureCode.invalidCredentials));
    });

    test('username is unique case-insensitively (docs/01 Q7)', () async {
      await expectLater(
          api.register(email: 'o@x.com', username: 'VALERA', password: _pass),
          failsWith(FailureCode.usernameTaken));
    });

    test('e-mail is unique (R-AUTH-2)', () async {
      await expectLater(
          api.register(email: 'V@x.com', username: 'other', password: _pass),
          failsWith(FailureCode.emailTaken));
    });

    test('delete account removes the user (R-SET-2)', () async {
      await api.deleteAccount(password: _pass);
      await expectLater(api.login(identifier: 'valera', password: _pass),
          failsWith(FailureCode.invalidCredentials));
    });
  });

  group('progress (docs/04 §4)', () {
    test('the worked example from docs/04, step by step', () async {
      var o = await api.submitStageResult(win(1, 800, 60, 'a1'));
      expect((o.previousBest, o.savedBest, o.totalScore, o.coins),
          (null, 800, 800, 60));
      // A loss on stage 2 is never submitted: nothing changes.
      o = await api.submitStageResult(win(2, 1200, 90, 'a2'));
      expect((o.totalScore, o.coins), (2000, 150));
      o = await api.submitStageResult(win(1, 700, 55, 'a3')); // worse replay
      expect((o.previousBest, o.savedBest, o.totalScore, o.coins),
          (800, 800, 2000, 205));
      o = await api.submitStageResult(win(1, 950, 70, 'a4')); // better replay
      expect((o.previousBest, o.savedBest, o.totalScore, o.coins),
          (800, 950, 2150, 275));
      expect(o.isNewRecord, isTrue);
    });

    test('invariant: total == sum of best scores', () async {
      await api.submitStageResult(win(1, 500, 10, 'b1'));
      await api.submitStageResult(win(2, 300, 10, 'b2'));
      await api.submitStageResult(win(1, 900, 10, 'b3'));
      final stages = await api.completedStages();
      final sum = stages.fold<int>(0, (s, p) => s + p.bestScore);
      expect((await api.me()).totalScore, sum);
    });

    test('a retried attempt does not pay twice', () async {
      await api.submitStageResult(win(1, 800, 60, 'same'));
      final again = await api.submitStageResult(win(1, 800, 60, 'same'));
      expect(again.coinsAdded, 0);
      expect(again.coins, 60);
    });

    test('cannot skip ahead to a locked stage', () async {
      await expectLater(api.submitStageResult(win(3, 100, 1, 'x')),
          failsWith(FailureCode.stageLocked));
    });

    test('next stage follows the highest completed one (R-MENU-2)', () async {
      expect((await api.me()).nextStage, 1);
      await api.submitStageResult(win(1, 100, 1, 'n1'));
      expect((await api.me()).nextStage, 2);
    });

    test('reset progress keeps the account (R-SET-1)', () async {
      await api.submitStageResult(win(1, 800, 60, 'r1'));
      await api.resetProgress();
      final me = await api.me();
      expect((me.totalScore, me.coins, me.maxLives, me.nextStage),
          (0, 0, 3, 1));
    });
  });

  group('shop and inventory (docs/04 §5–6)', () {
    late FakeBackend rich;

    setUp(() async {
      rich = FakeBackend.seeded(password: _pass);
      await rich.login(identifier: 'toto', password: _pass); // 4200 coins
    });

    test('owned skins are hidden from the shop (R-SHOP-6)', () async {
      final ids = (await rich.shop()).map((i) => i.id);
      expect(ids, isNot(contains('paddle_neon')));
      expect(ids, contains('paddle_wood'));
    });

    test('Life+ applies instantly and is not in the inventory', () async {
      await rich.logout();
      await rich.login(identifier: 'Jordi', password: _pass); // 5200, 3 lives
      final out = await rich.buy('life_plus'); // costs 1500
      expect((out.coins, out.maxLives), (3700, 4));
      expect((await rich.inventory()).map((i) => i.id),
          isNot(contains('life_plus')));
      final price = (await rich.shop()).firstWhere((i) => i.id == 'life_plus');
      expect(price.price, 3000); // gets more expensive
    });

    test('Life+ disappears at the cap', () async {
      // toto already has 6 lives
      expect((await rich.shop()).map((i) => i.id), isNot(contains('life_plus')));
      await expectLater(
          rich.buy('life_plus'), failsWith(FailureCode.maxLivesReached));
    });

    test('cannot buy without coins, cannot buy twice', () async {
      await expectLater(api.buy('paddle_wood'),
          failsWith(FailureCode.notEnoughCoins));
      await rich.buy('paddle_wood');
      await expectLater(
          rich.buy('paddle_wood'), failsWith(FailureCode.alreadyOwned));
    });

    test('equip only what you own, of the right kind (R-INV-2)', () async {
      await expectLater(rich.equip(ItemKind.paddleSkin, 'paddle_wood'),
          failsWith(FailureCode.notOwned));
      await expectLater(rich.equip(ItemKind.paddleSkin, 'ball_pixel'),
          failsWith(FailureCode.notOwned));
      await rich.equip(ItemKind.ballSkin, null);
      expect((await rich.me()).equippedBall, isNull);
    });
  });

  group('leaderboard (R-LB-*)', () {
    test('top 10 and my rank, ties share a rank', () async {
      final seeded = FakeBackend.seeded(password: _pass);
      await seeded.login(identifier: 'tie2', password: _pass);
      final lb = await seeded.leaderboard();
      expect(lb.top.length, 10);
      expect(lb.top.first.username, 'toto');
      expect(lb.top.map((e) => e.rank), [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]);
      // tie1 and tie2 both have 10000 points: both are #11, nobody is #12.
      expect((lb.me.username, lb.me.rank), ('tie2', 11));
    });
  });

  test('offline mode produces a network failure, not a crash', () async {
    api.offline = true;
    await expectLater(api.me(), failsWith(FailureCode.network));
  });
}
