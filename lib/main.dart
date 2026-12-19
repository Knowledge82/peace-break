// Entry point: load the stages, pick the backend, start the app.

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/providers.dart';
import 'core/env.dart';
import 'data/fake/fake_backend.dart';
import 'data/stage_catalog.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The game is designed for portrait; rotation would resize the field.
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  final catalog = await StageCatalog.load(rootBundle);

  if (Env.useSupabase) {
    // Real backend: milestone M2+. Until then, say it clearly instead of
    // silently running on the fake.
    runApp(const _ConfigErrorApp(
        'BACKEND=supabase is not implemented yet. Use BACKEND=fake.'));
    return;
  }

  final backend = FakeBackend.seeded(
    password: Env.fakePassword,
    stages: {
      for (final s in catalog.all)
        s.id: StageInfo(name: s.name, maxScore: s.maxScore, maxCoins: s.maxCoins),
    },
    // A small delay makes loading states visible, like on a real network.
    latency: const Duration(milliseconds: 250),
  );

  runApp(ProviderScope(
    // Riverpod 3 retries failed providers automatically. We prefer to show
    // the error with a "Retry" button and let the player decide.
    retry: (_, _) => null,
    overrides: [
      stageCatalogProvider.overrideWithValue(catalog),
      authRepoProvider.overrideWithValue(backend),
      profileRepoProvider.overrideWithValue(backend),
      progressRepoProvider.overrideWithValue(backend),
      shopRepoProvider.overrideWithValue(backend),
      leaderboardRepoProvider.overrideWithValue(backend),
    ],
    child: const PeaceBreakApp(),
  ));
}

class _ConfigErrorApp extends StatelessWidget {
  const _ConfigErrorApp(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(message, textAlign: TextAlign.center),
          ),
        ),
      ),
    );
  }
}
