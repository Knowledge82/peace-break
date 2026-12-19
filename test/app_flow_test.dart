// Widget tests: the real app (router, screens, providers) on the fake
// backend, driven like a user would. No phone needed.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:peace_break/app/app.dart';
import 'package:peace_break/app/providers.dart';
import 'package:peace_break/data/fake/fake_backend.dart';
import 'package:peace_break/data/stage_catalog.dart';

const _pass = 'Test1234!';

Future<FakeBackend> pumpApp(WidgetTester tester) async {
  final backend = FakeBackend.seeded(password: _pass);
  await tester.pumpWidget(ProviderScope(
    retry: (_, _) => null,
    overrides: [
      stageCatalogProvider.overrideWithValue(StageCatalog(const {})),
      authRepoProvider.overrideWithValue(backend),
      profileRepoProvider.overrideWithValue(backend),
      progressRepoProvider.overrideWithValue(backend),
      shopRepoProvider.overrideWithValue(backend),
      leaderboardRepoProvider.overrideWithValue(backend),
    ],
    child: const PeaceBreakApp(),
  ));
  await tester.pumpAndSettle();
  return backend;
}

Future<void> logIn(WidgetTester tester, String who, String password) async {
  await tester.enterText(find.byType(TextFormField).at(0), who);
  await tester.enterText(find.byType(TextFormField).at(1), password);
  await tester.tap(find.text('Log in'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('without a session the app shows the login screen (R-GEN-1)',
      (tester) async {
    await pumpApp(tester);
    expect(find.text('Log in'), findsOneWidget);
  });

  testWidgets('login with a seeded player lands on the menu', (tester) async {
    await pumpApp(tester);
    await logIn(tester, 'toto', _pass);
    expect(find.text('toto'), findsOneWidget);
    expect(find.textContaining('Continue'), findsOneWidget);
  });

  testWidgets('wrong password shows an error and stays on login (R-AUTH-9)',
      (tester) async {
    await pumpApp(tester);
    await logIn(tester, 'toto', 'Wrong123!');
    expect(find.text('Wrong username/e-mail or password.'), findsOneWidget);
    expect(find.text('Log in'), findsOneWidget);
  });

  testWidgets('log out returns to login', (tester) async {
    await pumpApp(tester);
    await logIn(tester, 'toto', _pass);
    await tester.scrollUntilVisible(find.text('Log out'), 100);
    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();
    expect(find.text('Log in'), findsOneWidget);
  });
}
