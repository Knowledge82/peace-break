// Hosts one stage: info bar on top, the Flame game below, Flutter overlays
// for pause / lost / won on top of the game (R-STG-8..12, R-DONE-2..4).
//
// The game never talks to the backend. It calls onFinished once, and THIS
// screen sends the result and shows the summary (ADR-004).

import 'package:flame/game.dart' show GameWidget;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../domain/models.dart';
import '../../domain/rules.dart';
import '../../domain/stage_config.dart';
import '../../game/peace_break_game.dart';
import '../../game/sim.dart';
import '../../widgets/common.dart';
import '../../widgets/messages.dart';

class StageScreen extends ConsumerStatefulWidget {
  const StageScreen({super.key, required this.stageId});

  final int stageId;

  @override
  ConsumerState<StageScreen> createState() => _StageScreenState();
}

enum _Overlay { none, paused, lost, saving, won, saveError }

class _StageScreenState extends ConsumerState<StageScreen> {
  StageConfig? _config;
  PeaceBreakGame? _game;
  String _attemptId = '';
  _Overlay _overlay = _Overlay.none;
  StageOutcome? _outcome;
  SubmitOutcome? _saved;
  String? _saveError;
  late final AppLifecycleListener _lifecycle;

  /// Locked = beyond the next playable stage (no skipping ahead via URL).
  bool get _locked {
    final profile = ref.read(sessionProvider);
    return profile == null || widget.stageId > profile.nextStage;
  }

  @override
  void initState() {
    super.initState();
    _config = ref.read(stageCatalogProvider)[widget.stageId];
    if (_config != null && !_locked) _start();
    // Phone call, home button, notification shade: pause, never keep
    // running unseen (R-GEN-9, and fair to the player).
    _lifecycle = AppLifecycleListener(
      onInactive: _autoPause,
      onHide: _autoPause,
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  // -------------------------------------------------------------- flow

  void _start() {
    final profile = ref.read(sessionProvider);
    final config = _config;
    if (profile == null || config == null) return;
    _attemptId = const Uuid().v4(); // new attempt = new id (docs/03 §4)
    _outcome = null;
    _saved = null;
    _saveError = null;
    _overlay = _Overlay.none;
    _game = PeaceBreakGame(
      config: config,
      loadout: profile.loadout,
      onFinished: _onFinished,
    );
  }

  void _restart() => setState(_start);

  void _onFinished(StageOutcome outcome) {
    _outcome = outcome;
    if (!outcome.won) {
      // A loss is never sent: nothing changes in the database (docs/04 §4).
      setState(() => _overlay = _Overlay.lost);
      return;
    }
    _submit();
  }

  Future<void> _submit() async {
    final outcome = _outcome;
    if (outcome == null) return;
    setState(() => _overlay = _Overlay.saving);
    try {
      final saved = await ref.read(progressRepoProvider).submitStageResult(
            StageResult(
              attemptId: _attemptId, // same id on retry: never paid twice
              stageId: widget.stageId,
              score: outcome.score,
              coins: outcome.coins,
              won: true,
            ),
          );
      // After an await the screen may be gone; ref must not be used then.
      if (!mounted) return;
      final profile = ref.read(sessionProvider);
      if (profile != null) {
        ref.read(sessionProvider.notifier).replace(profile.copyWith(
              coins: saved.coins,
              totalScore: saved.totalScore,
              nextStage: saved.nextStage,
            ));
      }
      ref.invalidate(completedStagesProvider);
      setState(() {
        _saved = saved;
        _overlay = _Overlay.won;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saveError = failureMessage(e);
        _overlay = _Overlay.saveError;
      });
    }
  }

  void _pause() {
    if (_overlay != _Overlay.none) return;
    _game?.setPaused(true);
    setState(() => _overlay = _Overlay.paused);
  }

  void _autoPause() {
    if (mounted) _pause();
  }

  void _resume() {
    _game?.setPaused(false);
    setState(() => _overlay = _Overlay.none);
  }

  void _toMenu() => context.go(Routes.menu);

  // -------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final config = _config;
    final game = _game;
    if (config == null || game == null) {
      return _Unavailable(
        message: config == null
            ? 'Stage ${widget.stageId} does not exist.'
            : 'Stage ${widget.stageId} is locked. Clear the previous stages first.',
      );
    }

    return PopScope(
      canPop: false, // the back button pauses instead of killing the game
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_overlay == _Overlay.none) {
          _pause();
        } else if (_overlay != _Overlay.saving) {
          _toMenu();
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              _InfoBar(
                stage: config,
                game: game,
                onPause: _pause,
              ),
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onPanDown: (d) => game.movePaddleTo(d.localPosition.dx),
                        onPanUpdate: (d) =>
                            game.movePaddleTo(d.localPosition.dx),
                        onPanEnd: (_) => game.launch(),
                        onTapUp: (_) => game.launch(),
                        // New key per attempt: a restart builds a fresh game.
                        child: GameWidget(
                          key: ValueKey(_attemptId),
                          game: game,
                        ),
                      ),
                    ),
                    if (_overlay != _Overlay.none)
                      Positioned.fill(child: _buildOverlay()),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOverlay() {
    return switch (_overlay) {
      _Overlay.none => const SizedBox.shrink(),
      _Overlay.paused => _Panel(
          title: 'Paused',
          icon: Icons.pause_circle_outline,
          actions: [
            _Action('Resume', Icons.play_arrow, _resume, primary: true),
            _Action('Restart', Icons.replay, _restart),
            _Action('Exit to menu', Icons.home_outlined, _toMenu),
          ],
        ),
      _Overlay.lost => _Panel(
          title: 'Stage failed',
          icon: Icons.heart_broken_outlined,
          color: AppColors.life,
          body: const Text('No lives left. Your saved progress is unchanged.',
              textAlign: TextAlign.center),
          actions: [
            _Action('Retry', Icons.replay, _restart, primary: true),
            _Action('Main menu', Icons.home_outlined, _toMenu),
          ],
        ),
      _Overlay.saving => const _Panel(
          title: 'Saving…',
          icon: Icons.cloud_upload_outlined,
          body: Padding(
            padding: EdgeInsets.all(8),
            child: CircularProgressIndicator(),
          ),
          actions: [],
        ),
      _Overlay.saveError => _Panel(
          title: 'Could not save',
          icon: Icons.cloud_off,
          color: Theme.of(context).colorScheme.error,
          body: Text(
            '${_saveError ?? ''}\nYour result is kept until you leave this screen.',
            textAlign: TextAlign.center,
          ),
          actions: [
            _Action('Retry saving', Icons.refresh, _submit, primary: true),
            _Action('Leave without saving', Icons.close, _toMenu),
          ],
        ),
      _Overlay.won => _buildWon(),
    };
  }

  Widget _buildWon() {
    final saved = _saved!;
    final hasNext = widget.stageId < Rules.stageCount;
    final rows = saved.isFirstWin
        ? [
            _SummaryRow('Score', '${saved.newScore}'),
            _SummaryRow('Coins earned', '+${saved.coinsAdded}'),
          ]
        : [
            // R-DONE-2: old / new / kept score on a replay
            _SummaryRow('Last score', '${saved.previousBest}'),
            _SummaryRow('New score', '${saved.newScore}'),
            _SummaryRow('Saved score', '${saved.savedBest}',
                highlight: saved.isNewRecord),
            _SummaryRow('Coins added', '+${saved.coinsAdded}'),
          ];
    return _Panel(
      title: saved.isFirstWin
          ? 'Stage cleared!'
          : (saved.isNewRecord ? 'New record!' : 'Stage cleared'),
      icon: Icons.emoji_events,
      color: AppColors.coin,
      body: Column(mainAxisSize: MainAxisSize.min, children: rows),
      actions: [
        if (hasNext)
          _Action('Next stage', Icons.arrow_forward,
              () => context.go(Routes.stage(widget.stageId + 1)),
              primary: true),
        if (!saved.isFirstWin)
          _Action('Completed stages', Icons.grid_view_rounded,
              () => context.go(Routes.completed)),
        _Action('Main menu', Icons.home_outlined, _toMenu,
            primary: !hasNext),
      ],
    );
  }
}

// ------------------------------------------------------------ info bar

class _InfoBar extends StatelessWidget {
  const _InfoBar({
    required this.stage,
    required this.game,
    required this.onPause,
  });

  final StageConfig stage;
  final PeaceBreakGame game;
  final VoidCallback onPause;

  static const Map<PowerUp, IconData> _effectIcons = {
    PowerUp.widePaddle: Icons.unfold_more,
    PowerUp.narrowPaddle: Icons.unfold_less,
    PowerUp.fastBall: Icons.fast_forward,
    PowerUp.slowBall: Icons.slow_motion_video,
    PowerUp.fireBall: Icons.local_fire_department,
    PowerUp.invertControls: Icons.swap_horiz,
    PowerUp.ghostBall: Icons.visibility_off,
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.surface,
      padding: const EdgeInsets.fromLTRB(8, 6, 16, 6),
      child: ValueListenableBuilder<HudState>(
        valueListenable: game.hud,
        builder: (context, hud, _) => Row(
          children: [
            IconButton(
              tooltip: 'Pause',
              icon: const Icon(Icons.pause_circle_filled, size: 32),
              onPressed: onPause,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Stage ${stage.id}',
                      style: const TextStyle(
                          fontSize: 12, color: Colors.white60)),
                  Text(stage.name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ],
              ),
            ),
            for (final e in hud.effects)
              if (_effectIcons[e] != null)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Icon(_effectIcons[e],
                      size: 18,
                      color: e.isGood ? AppColors.good : AppColors.life),
                ),
            LivesBadge(hud.lives),
            const SizedBox(width: 14),
            Text('${hud.score}',
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(width: 14),
            CoinBadge(hud.coins),
          ],
        ),
      ),
    );
  }
}

// -------------------------------------------------------------- panels

class _Action {
  const _Action(this.label, this.icon, this.onPressed, {this.primary = false});

  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final bool primary;
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.title,
    required this.icon,
    required this.actions,
    this.body,
    this.color,
  });

  final String title;
  final IconData icon;
  final Widget? body;
  final Color? color;
  final List<_Action> actions;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black.withValues(alpha: 0.6),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(icon, size: 56, color: color ?? AppColors.accent),
                  const SizedBox(height: 12),
                  Text(title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 24, fontWeight: FontWeight.w800)),
                  if (body != null) ...[
                    const SizedBox(height: 16),
                    Center(child: body),
                  ],
                  for (final a in actions) ...[
                    const SizedBox(height: 12),
                    a.primary
                        ? FilledButton.icon(
                            onPressed: a.onPressed,
                            icon: Icon(a.icon),
                            label: Text(a.label))
                        : OutlinedButton.icon(
                            onPressed: a.onPressed,
                            icon: Icon(a.icon),
                            label: Text(a.label)),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow(this.label, this.value, {this.highlight = false});

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Text(value,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: highlight ? AppColors.good : null,
              )),
        ],
      ),
    );
  }
}

class _Unavailable extends StatelessWidget {
  const _Unavailable({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline, size: 48),
              const SizedBox(height: 12),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => context.go(Routes.menu),
                child: const Text('Back to menu'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
