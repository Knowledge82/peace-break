// R-INV-1..3: owned skins (never Life+), equip / remove, show what's on.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/models.dart';
import '../../widgets/common.dart';
import '../../widgets/messages.dart';

class InventoryScreen extends ConsumerStatefulWidget {
  const InventoryScreen({super.key});

  @override
  ConsumerState<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends ConsumerState<InventoryScreen> {
  bool _busy = false;

  Future<void> _toggle(InventoryItem item) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      // Equipped -> remove (null). Not equipped -> put it on; the backend
      // replaces whatever skin of the same kind was on before.
      await ref
          .read(shopRepoProvider)
          .equip(item.kind, item.equipped ? null : item.id);
      if (!mounted) return;
      // The game reads skins from the profile, so refresh it.
      await ref.read(sessionProvider.notifier).refresh();
      if (!mounted) return;
      ref.invalidate(inventoryProvider);
    } catch (e) {
      if (mounted) showMessage(context, failureMessage(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(inventoryProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Inventory')),
      body: AsyncView<List<InventoryItem>>(
        value: items,
        onRetry: () => ref.invalidate(inventoryProvider),
        builder: (list) {
          if (list.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Nothing here yet.\nBuy paddle and ball skins in the shop.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          final paddles =
              list.where((i) => i.kind == ItemKind.paddleSkin).toList();
          final balls = list.where((i) => i.kind == ItemKind.ballSkin).toList();
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (paddles.isNotEmpty) ...[
                const _Header('Paddle skins'),
                for (final i in paddles) _tile(i),
              ],
              if (balls.isNotEmpty) ...[
                const SizedBox(height: 16),
                const _Header('Ball skins'),
                for (final i in balls) _tile(i),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _tile(InventoryItem item) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: item.equipped
            ? const BorderSide(color: AppColors.good, width: 2)
            : BorderSide.none,
      ),
      child: ListTile(
        title: Text(item.name,
            style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(item.equipped ? 'Equipped' : item.description),
        leading: Icon(
          item.equipped ? Icons.check_circle : Icons.circle_outlined,
          color: item.equipped ? AppColors.good : Colors.white38,
        ),
        trailing: OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size(96, 40)),
          onPressed: _busy ? null : () => _toggle(item),
          child: Text(item.equipped ? 'Remove' : 'Equip'),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4, left: 4),
      child: Text(text,
          style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: Colors.white60)),
    );
  }
}
