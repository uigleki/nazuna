import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../library/lyrics.dart';
import '../../model/song.dart';
import '../accent.dart';
import '../l10n.dart';
import '../theme.dart';
import '../tokens.dart';
import 'lyrics_line.dart';
import 'lyrics_motion.dart';
import 'lyrics_painter.dart';

class LyricsView extends StatelessWidget {
  const LyricsView({
    super.key,
    required this.song,
    required this.lyrics,
    required this.style,
    required this.plainStyle,
  });

  final Song song;
  final Lyrics lyrics;

  /// The type of timed lyrics, which are sung along to.
  final TextStyle style;

  /// The type of lyrics without times, which are read.
  final TextStyle plainStyle;

  @override
  Widget build(BuildContext context) {
    final locale = songLocale(song);
    return RepaintBoundary(
      child: lyrics.timed
          ? _TimedLyrics(
              key: ObjectKey(lyrics),
              lyrics: lyrics,
              locale: locale,
              style: style,
            )
          : ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (rect) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x00000000),
                  Color(0xFF000000),
                  Color(0xFF000000),
                  Color(0x00000000),
                ],
                stops: [0, 0.12, 0.82, 1],
              ).createShader(rect),
              child: ListView.builder(
                key: ObjectKey(lyrics),
                padding: const EdgeInsets.symmetric(
                  vertical: Space.xxxl,
                  horizontal: LinePadding.horizontal,
                ),
                itemCount: lyrics.lines.length,
                itemBuilder: (context, i) => Padding(
                  padding: const EdgeInsets.only(bottom: Space.s),
                  child: Text(
                    lyrics.lines[i].text,
                    locale: locale,
                    style: plainStyle.copyWith(color: context.onPlayer),
                  ),
                ),
              ),
            ),
    );
  }
}

class _TimedLyrics extends StatefulWidget {
  const _TimedLyrics({
    super.key,
    required this.lyrics,
    required this.locale,
    required this.style,
  });

  final Lyrics lyrics;
  final Locale? locale;
  final TextStyle style;

  @override
  State<_TimedLyrics> createState() => _TimedLyricsState();
}

class _TimedLyricsState extends State<_TimedLyrics>
    with SingleTickerProviderStateMixin {
  late final _motion = LyricsMotion(
    this,
    lyrics: widget.lyrics,
    player: context.read(),
    locale: widget.locale,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion.calm = MediaQuery.disableAnimationsOf(context);
    // Coming back into view, time has passed without any ticks
    if (TickerMode.valuesOf(context).enabled) _motion.start();
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerSignal: (event) {
        if (event is! PointerScrollEvent) return;
        GestureBinding.instance.pointerSignalResolver.register(event, (_) {
          _motion.scrollBy(-event.scrollDelta.dy);
        });
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragDown: (_) => _motion.touch(),
        onVerticalDragCancel: _motion.release,
        onVerticalDragStart: (_) => _motion.grab(),
        onVerticalDragUpdate: (d) => _motion.dragBy(d.delta.dy),
        onVerticalDragEnd: (d) => _motion.letGo(d.velocity.pixelsPerSecond.dy),
        child: Stack(
          fit: StackFit.expand,
          children: [
            LayoutBuilder(
              builder: (context, box) {
                _motion.layOut(
                  box.biggest,
                  // Bold, as lyrics sung along to are in other players
                  style: DefaultTextStyle.of(context).style.merge(
                    widget.style.copyWith(
                      fontWeight: FontWeight.w700,
                      color: context.onPlayer,
                    ),
                  ),
                  scaler: MediaQuery.textScalerOf(context),
                  direction: Directionality.of(context),
                  pixelRatio: MediaQuery.devicePixelRatioOf(context),
                );
                return CustomPaint(
                  painter: LyricsPainter(_motion, ink: context.onPlayer),
                  child: Flow(
                    delegate: LyricsDelegate(_motion),
                    children: [
                      for (final (i, line) in _motion.lines.indexed)
                        ListenableBuilder(
                          listenable: line,
                          builder: (_, _) => SizedBox(
                            height: line.height,
                            child: line.empty
                                ? null
                                : _LineTarget(motion: _motion, index: i),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 44,
              child: Center(
                child: ValueListenableBuilder(
                  valueListenable: _motion.following,
                  builder: (context, following, child) => IgnorePointer(
                    ignoring: following,
                    child: AnimatedScale(
                      scale: following ? 0.8 : 1,
                      duration: Durations.short4,
                      curve: Curves.easeOutBack,
                      child: AnimatedOpacity(
                        opacity: following ? 0 : 1,
                        duration: Durations.short3,
                        child: child,
                      ),
                    ),
                  ),
                  child: Accent(
                    child: FilledButton.icon(
                      onPressed: _motion.follow,
                      icon: const Icon(Icons.my_location_rounded, size: 18),
                      label: Text(context.l10n.currentLine),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What a line is to the pointer and to a screen reader.
class _LineTarget extends StatelessWidget {
  const _LineTarget({required this.motion, required this.index});

  final LyricsMotion motion;
  final int index;

  @override
  Widget build(BuildContext context) {
    final line = motion.lines[index];
    return Semantics(
      label: line.text!.plainText,
      onTap: () => motion.seekTo(index),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => motion.hover(line, true),
        onExit: (_) => motion.hover(line, false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: () {
            if (!motion.caught) motion.seekTo(index);
          },
          child: ExcludeSemantics(
            child: Container(
              alignment: AlignmentDirectional.centerEnd,
              padding: const EdgeInsets.symmetric(
                horizontal: LinePadding.horizontal,
              ),
              child: Text(
                formatDuration(motion.lyrics.lines[index].time!),
                style: context.text.labelMedium!.copyWith(
                  color: context.onPlayer.withValues(alpha: 0.7),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
