// R-LB-1..3: top 10, my own rank, fresh data on every opening.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/models.dart';
import '../../widgets/common.dart';

class LeaderboardScreen extends ConsumerWidget {
  const LeaderboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final board = ref.watch(leaderboardProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Top 10')),
      body: AsyncView<Leaderboard>(
        value: board,
        onRetry: () => ref.invalidate(leaderboardProvider),
        builder: (lb) {
          final meInTop = lb.top.any((e) => e.username == lb.me.username);
          return RefreshIndicator(
            onRefresh: () => ref.refresh(leaderboardProvider.future),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                for (final e in lb.top)
                  _Row(entry: e, isMe: e.username == lb.me.username),
                const SizedBox(height: 24),
                const Text('Your rank',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontWeight: FontWeight.w700, color: AppColors.coin)),
                const SizedBox(height: 8),
                _Row(entry: lb.me, isMe: true),
                if (meInTop)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text("You're in the top 10!",
                        textAlign: TextAlign.center),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.entry, required this.isMe});

  final LeaderboardEntry entry;
  final bool isMe;

  static const _medals = {
    1: Color(0xFFFFD54F),
    2: Color(0xFFCFD8DC),
    3: Color(0xFFD7A26C),
  };

  @override
  Widget build(BuildContext context) {
    final medal = _medals[entry.rank];
    return Card(
      color: isMe ? AppColors.accent.withValues(alpha: 0.25) : null,
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: medal ?? Colors.white12,
          foregroundColor: medal != null ? Colors.black : Colors.white,
          child: Text('#${entry.rank}',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
        ),
        title: Text(entry.username,
            style: TextStyle(
                fontWeight: isMe ? FontWeight.w800 : FontWeight.w500)),
        trailing: Text('${entry.totalScore}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      ),
    );
  }
}
