// R-SHOP-1..7: balance, items with price and description, confirmation,
// purchase. Owned skins are not listed (the backend filters them).

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/models.dart';
import '../../widgets/common.dart';
import '../../widgets/messages.dart';

class ShopScreen extends ConsumerStatefulWidget {
  const ShopScreen({super.key});

  @override
  ConsumerState<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends ConsumerState<ShopScreen> {
  /// Id of the item being bought. While set, every Buy button is disabled:
  /// a double tap can not start two purchases (the backend also refuses).
  String? _buying;

  Future<void> _buy(ShopItem item) async {
    final ok = await confirm(
      context,
      title: 'Buy ${item.name}?',
      message: '${item.description}\n\nPrice: ${item.price} coins.',
      confirmLabel: 'Buy',
    );
    if (!ok || !mounted) return;

    setState(() => _buying = item.id);
    try {
      final result = await ref.read(shopRepoProvider).buy(item.id);
      if (!mounted) return;
      final profile = ref.read(sessionProvider);
      if (profile != null) {
        // Life+ is applied instantly (R-SHOP-7): maxLives comes back too.
        ref.read(sessionProvider.notifier).replace(
            profile.copyWith(coins: result.coins, maxLives: result.maxLives));
      }
      ref
        ..invalidate(shopProvider)
        ..invalidate(inventoryProvider);
      showMessage(
        context,
        item.kind == ItemKind.lifePlus
            ? 'Max lives is now ${result.maxLives}!'
            : '${item.name} is in your inventory.',
      );
    } catch (e) {
      if (mounted) showMessage(context, failureMessage(e), error: true);
    } finally {
      if (mounted) setState(() => _buying = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final coins = ref.watch(sessionProvider)?.coins ?? 0;
    final items = ref.watch(shopProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Shop'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: CoinBadge(coins, size: 20),
          ),
        ],
      ),
      body: AsyncView<List<ShopItem>>(
        value: items,
        onRetry: () => ref.invalidate(shopProvider),
        builder: (list) {
          if (list.isEmpty) {
            return const Center(child: Text('You own everything. Impressive!'));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: list.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (context, i) {
              final item = list[i];
              final affordable = coins >= item.price;
              return _ItemCard(
                item: item,
                affordable: affordable,
                busy: _buying == item.id,
                onBuy: _buying == null && affordable ? () => _buy(item) : null,
              );
            },
          );
        },
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({
    required this.item,
    required this.affordable,
    required this.busy,
    required this.onBuy,
  });

  final ShopItem item;
  final bool affordable;
  final bool busy;
  final VoidCallback? onBuy;

  IconData get _icon => switch (item.kind) {
        ItemKind.lifePlus => Icons.favorite,
        ItemKind.paddleSkin => Icons.horizontal_rule_rounded,
        ItemKind.ballSkin => Icons.circle,
      };

  Color get _color => switch (item.id) {
        'life_plus' => AppColors.life,
        'paddle_wood' => const Color(0xFFB07A47),
        'paddle_neon' => const Color(0xFF7CF6FF),
        'ball_fire' => const Color(0xFFFF8A3D),
        _ => Colors.white,
      };

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: Colors.white10,
              child: Icon(_icon, color: _color, size: 30),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.name,
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(item.description,
                      style: const TextStyle(
                          fontSize: 13, color: Colors.white70)),
                  const SizedBox(height: 8),
                  CoinBadge(item.price, size: 16),
                  if (!affordable)
                    const Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: Text('Not enough coins',
                          style: TextStyle(fontSize: 12, color: Colors.white54)),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(80, 44)),
              onPressed: onBuy,
              child: busy
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Buy'),
            ),
          ],
        ),
      ),
    );
  }
}
