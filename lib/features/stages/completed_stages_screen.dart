// R-DONE-1: completed stages with their best score; tap to replay.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../domain/models.dart';
import '../../widgets/common.dart';

class CompletedStagesScreen extends ConsumerWidget {
  const CompletedStagesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stages = ref.watch(completedStagesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Completed stages')),
      body: AsyncView<List<StageProgress>>(
        value: stages,
        onRetry: () => ref.invalidate(completedStagesProvider),
        builder: (list) {
          if (list.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No completed stages yet.\nClear stage 1 to see it here.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return GridView.builder(
            padding: const EdgeInsets.all(16),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.85,
            ),
            itemCount: list.length,
            itemBuilder: (context, i) => _StageTile(list[i]),
          );
        },
      ),
    );
  }
}

class _StageTile extends StatelessWidget {
  const _StageTile(this.stage);

  final StageProgress stage;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.go(Routes.stage(stage.stageId)),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('${stage.stageId}',
                  style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: AppColors.accent)),
              const SizedBox(height: 4),
              Text(stage.name,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12)),
              const SizedBox(height: 6),
              Text('Best: ${stage.bestScore}',
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              const Icon(Icons.replay, size: 16, color: Colors.white54),
            ],
          ),
        ),
      ),
    );
  }
}
