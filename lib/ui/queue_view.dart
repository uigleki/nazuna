import 'package:material_ui/material_ui.dart';

import '../playback/player.dart';
import '../playback/queue.dart';
import 'app_scope.dart';
import 'covers.dart';
import 'l10n.dart';
import 'song_actions.dart';
import 'theme.dart';
import 'tokens.dart';

class QueueView extends StatefulWidget {
  const QueueView({super.key, required this.player, this.heading});

  final PlayerController player;

  /// What follows the title, or null where something else names the queue.
  final List<Widget>? heading;

  @override
  State<QueueView> createState() => _QueueViewState();
}

class _QueueViewState extends State<QueueView> {
  static const _extent = Sizes.listItem;

  late final _scroll = ScrollController(
    // One played song stays in sight above the current one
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
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => ListenableBuilder(
      listenable: _player,
      builder: (context, _) {
        final queue = _player.queue;
        final heading = widget.heading;
        final left = queue.items.length - queue.index - 1;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.s, 0, Space.s, Space.s),
              child: Row(
                spacing: Space.s,
                children: [
                  if (heading != null)
                    Text(
                      context.l10n.queue,
                      style: context.text.titleLarge!.copyWith(
                        color: context.onPlayer,
                      ),
                    ),
                  Expanded(
                    child: Text(
                      left <= 0
                          ? context.l10n.lastSong
                          : context.l10n.songsLeft(left),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodyMedium!.copyWith(
                        color: context.onPlayerDim,
                      ),
                    ),
                  ),
                  ...?heading,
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
                        // Material 3's dragged list item, raised to level 4
                        child: Material(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHigh,
                          elevation: 8,
                          borderRadius: BorderRadius.circular(Corner.large),
                          child: child,
                        ),
                      ),
                      itemBuilder: (context, i) => _QueueRow(
                        key: ObjectKey(queue.items[i]),
                        entry: queue.items[i],
                        index: i,
                        current: queue.index,
                        cover: box.maxWidth >= 240,
                        onTap: () => _player.jumpTo(i),
                        onRemove: () => _remove(i),
                      ),
                    ),
                    const SliverPadding(
                      padding: EdgeInsets.only(bottom: Space.xxl),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _QueueRow extends StatelessWidget {
  const _QueueRow({
    super.key,
    required this.entry,
    required this.index,
    required this.current,
    required this.cover,
    required this.onTap,
    required this.onRemove,
  });

  final QueueEntry entry;
  final int index;
  final int current;

  /// Whether there is room for the cover.
  final bool cover;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final song = entry.song;
    final on = index == current;
    final played = index < current;
    return SongMenuRegion(
      song: song,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Corner.large),
        child: Ink(
          decoration: BoxDecoration(
            color: on ? context.onPlayer.withValues(alpha: 0.16) : null,
            borderRadius: BorderRadius.circular(Corner.large),
          ),
          padding: const EdgeInsetsDirectional.only(start: Space.s),
          child: Row(
            spacing: Space.l,
            children: [
              if (cover)
                CoverBox(
                  song,
                  covers: context.app.covers,
                  size: Sizes.listImage,
                  radius: Corner.small,
                ),
              Expanded(
                child: SongText(
                  song,
                  titleStyle: TextStyle(
                    color: played ? context.onPlayerDim : context.onPlayer,
                    fontWeight: on ? FontWeight.w500 : null,
                  ),
                  artistStyle: TextStyle(color: context.onPlayerDim),
                ),
              ),
              Row(
                children: [
                  IconButton(
                    tooltip: context.l10n.remove,
                    onPressed: onRemove,
                    icon: const Icon(Icons.close_rounded),
                    color: context.onPlayerDim,
                  ),
                  ReorderableDragStartListener(
                    index: index,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.grab,
                      child: SizedBox.square(
                        dimension: Sizes.target,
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
            ],
          ),
        ),
      ),
    );
  }
}
