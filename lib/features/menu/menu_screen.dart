// R-MENU-1..3: who I am, how I'm doing, where I can go.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../domain/rules.dart';
import '../../widgets/common.dart';
import '../../widgets/messages.dart';

class MenuScreen extends ConsumerWidget {
  const MenuScreen({super.key});

  Future<void> _refresh(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(sessionProvider.notifier).refresh();
    } catch (e) {
      if (context.mounted) showMessage(context, failureMessage(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(sessionProvider);
    if (profile == null) return const SizedBox.shrink(); // router redirects

    final next = profile.nextStage;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Peace Break'),
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.go(Routes.settings),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _refresh(context, ref),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: [
            _StatsCard(
              username: profile.username,
              totalScore: profile.totalScore,
              coins: profile.coins,
              lives: profile.maxLives,
              nextStage: next,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(next == 1 ? 'Start — Stage 1' : 'Continue — Stage $next'),
              onPressed: () => context.go(Routes.stage(next)),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.grid_view_rounded),
              label: const Text('Completed stages'),
              onPressed: () => context.go(Routes.completed),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.emoji_events_outlined),
              label: const Text('Top players'),
              onPressed: () => context.go(Routes.leaderboard),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.storefront_outlined),
                    label: const Text('Shop'),
                    onPressed: () => context.go(Routes.shop),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.backpack_outlined),
                    label: const Text('Inventory'),
                    onPressed: () => context.go(Routes.inventory),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 32),
            TextButton.icon(
              icon: const Icon(Icons.logout),
              label: const Text('Log out'),
              onPressed: () => ref.read(sessionProvider.notifier).logout(),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatsCard extends StatelessWidget {
  const _StatsCard({
    required this.username,
    required this.totalScore,
    required this.coins,
    required this.lives,
    required this.nextStage,
  });

  final String username;
  final int totalScore;
  final int coins;
  final int lives;
  final int nextStage;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const CircleAvatar(
                  backgroundColor: AppColors.accent,
                  child: Icon(Icons.person, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(username,
                      style: const TextStyle(
                          fontSize: 22, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _Stat(label: 'Total score', value: Text('$totalScore',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
                _Stat(label: 'Coins', value: CoinBadge(coins)),
                _Stat(label: 'Lives', value: LivesBadge(lives)),
                _Stat(
                  label: 'Next stage',
                  value: Text('$nextStage/${Rules.stageCount}',
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final Widget value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.white60)),
        const SizedBox(height: 4),
        value,
      ],
    );
  }
}
