import 'package:material_ui/material_ui.dart';

import '../playback/player.dart';
import '../playback/queue.dart';
import 'app_scope.dart';
import 'covers.dart';
import 'l10n.dart';
import 'song_actions.dart';
import 'theme.dart';

class QueueView extends StatefulWidget {
  const QueueView({super.key, required this.player});

  final PlayerController player;

  @override
  State<QueueView> createState() => _QueueViewState();
}

class _QueueViewState extends State<QueueView> {
  static const _extent = 60.0;

  late final _scroll = ScrollController(
    // One played song stays in sight above the current one.
    initialScrollOffset:
        (widget.player.queue.index - 1).clamp(0, 1 << 30) * _extent,
  );

  PlayerController get _player => widget.player;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _remove(int index) {
    final title = _player.queue.items[index].song.title;
    final undo = _player.removeFromQueue(index);
    showUndo(context, context.l10n.removedSong(title), undo);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _player,
    builder: (context, _) {
      final queue = _player.queue;
      final left = queue.items.length - queue.index - 1;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 10),
            child: Row(
              children: [
                Text(
                  context.l10n.queue,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: context.onPlayer,
                  ),
                ),
                const Spacer(),
                Text(
                  left <= 0
                      ? context.l10n.lastSong
                      : context.l10n.songsLeft(left),
                  style: TextStyle(color: context.onPlayerDim),
                ),
              ],
            ),
          ),
          Expanded(
            child: Material(
              type: MaterialType.transparency,
              child: CustomScrollView(
                controller: _scroll,
                slivers: [
                  SliverReorderableList(
                    itemCount: queue.items.length,
                    itemExtent: _extent,
                    onReorderItem: _player.moveInQueue,
                    proxyDecorator: (child, _, animation) => ScaleTransition(
                      scale: Tween(begin: 1.0, end: 1.03).animate(animation),
                      child: Material(
                        color: Theme.of(context).brightness == Brightness.light
                            ? const Color(0xE6F4F1F6)
                            : const Color(0xE6303036),
                        elevation: 8,
                        borderRadius: BorderRadius.circular(14),
                        child: child,
                      ),
                    ),
                    itemBuilder: (context, i) => _QueueRow(
                      key: ObjectKey(queue.items[i]),
                      entry: queue.items[i],
                      index: i,
                      current: queue.index,
                      onTap: () => _player.jumpTo(i),
                      onRemove: () => _remove(i),
                    ),
                  ),
                  const SliverPadding(padding: EdgeInsets.only(bottom: 32)),
                ],
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _QueueRow extends StatelessWidget {
  const _QueueRow({
    super.key,
    required this.entry,
    required this.index,
    required this.current,
    required this.onTap,
    required this.onRemove,
  });

  final QueueEntry entry;
  final int index;
  final int current;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final song = entry.song;
    final on = index == current;
    final ink = context.onPlayer.withValues(alpha: index < current ? 0.5 : 1);
    final desktop = isDesktop(context);
    return Dismissible(
      key: ObjectKey(entry),
      direction: desktop ? DismissDirection.none : DismissDirection.endToStart,
      onDismissed: (_) => onRemove(),
      child: SongMenuRegion(
        song: song,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Ink(
            decoration: BoxDecoration(
              color: on ? context.onPlayer.withValues(alpha: 0.14) : null,
              borderRadius: BorderRadius.circular(14),
            ),
            padding: const EdgeInsets.only(left: 8),
            child: Row(
              children: [
                CoverBox(song, covers: context.app.covers, size: 44, radius: 9),
                const SizedBox(width: 12),
                Expanded(
                  child: SongText(
                    song,
                    titleStyle: TextStyle(
                      color: ink,
                      fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                    ),
                    artistStyle: TextStyle(
                      color: ink.withValues(alpha: ink.a * 0.7),
                    ),
                  ),
                ),
                if (desktop)
                  IconButton(
                    tooltip: context.l10n.remove,
                    onPressed: onRemove,
                    icon: const Icon(Icons.close_rounded, size: 18),
                    color: context.onPlayerDim,
                  ),
                ReorderableDragStartListener(
                  index: index,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Icon(
                        Icons.drag_handle_rounded,
                        color: context.onPlayerDim,
                        semanticLabel: context.l10n.reorder,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
