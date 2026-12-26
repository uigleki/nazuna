import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../playback/player.dart';
import '../l10n.dart';
import '../song_text.dart';
import '../tokens.dart';
import 'controls.dart';
import 'seek_bar.dart';

/// The mini player, which stays as it is under the open player's queue and lyrics.
class PhoneMini extends StatelessWidget {
  const PhoneMini({super.key, required this.textStart, this.onTap});

  /// Where the text starts, after the cover the sheet draws.
  final double textStart;

  /// What the song does when tapped.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerController>();
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final song = player.song;
        return Padding(
          padding: EdgeInsetsDirectional.only(start: textStart, end: Space.xs),
          child: Row(
            children: [
              Expanded(
                child: GestureDetector(
                  behavior: onTap == null ? null : HitTestBehavior.opaque,
                  onTap: onTap,
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: song == null
                        ? Text(context.l10n.nothingPlaying)
                        : SongText(song),
                  ),
                ),
              ),
              PlayerIcon(
                player.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                label: player.playing ? context.l10n.pause : context.l10n.play,
                onPressed: player.toggle,
              ),
              PlayerIcon(
                Icons.skip_next_rounded,
                label: context.l10n.next,
                onPressed: player.queue.following == null ? null : player.next,
              ),
            ],
          ),
        );
      },
    );
  }
}

class DesktopMini extends StatelessWidget {
  const DesktopMini({
    super.key,
    required this.textStart,
    required this.onQueue,
    required this.onLyrics,
  });

  /// Where the text starts, after the cover the sheet draws.
  final double textStart;
  final VoidCallback onQueue;
  final VoidCallback onLyrics;

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerController>();
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final song = player.song;
        return Padding(
          padding: EdgeInsetsDirectional.only(
            start: textStart,
            end: Space.s,
            top: Space.s,
            bottom: Space.s,
          ),
          // Spotify's player bar: the controls in the middle two fifths
          child: Row(
            spacing: Space.l,
            children: [
              Expanded(
                flex: 3,
                child: Row(
                  children: [
                    Flexible(
                      child: song == null
                          ? Text(context.l10n.nothingPlaying)
                          : SongText(song),
                    ),
                    if (song != null) FavoriteButton(song: song),
                  ],
                ),
              ),
              const Expanded(
                flex: 4,
                child: Column(
                  children: [
                    Expanded(
                      child: TransportButtons(
                        play: ButtonSizeVariant.small,
                        skip: ButtonSizeVariant.small,
                        toggle: ButtonSizeVariant.small,
                      ),
                    ),
                    Expanded(child: SeekBar(inlineTimes: true)),
                  ],
                ),
              ),
              Expanded(
                flex: 3,
                child: LayoutBuilder(
                  builder: (context, box) => Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      PlayerIcon(
                        Icons.lyrics_outlined,
                        label: context.l10n.lyrics,
                        onPressed: onLyrics,
                      ),
                      PlayerIcon(
                        Icons.queue_music_rounded,
                        label: context.l10n.queue,
                        onPressed: onQueue,
                      ),
                      if (box.maxWidth >= volumeWidth + 3 * Sizes.target)
                        const VolumeControl(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
