import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart' hide RepeatMode;
import 'package:provider/provider.dart';

import '../../data/settings.dart';
import '../../platform/platform.dart';
import '../../playback/player.dart';
import '../accent.dart';
import '../cover_box.dart';
import '../l10n.dart';
import '../menu.dart';
import '../motion.dart';
import '../song_menu.dart';
import '../song_text.dart';
import '../theme.dart';
import '../tokens.dart';
import 'controls.dart';
import 'seek_bar.dart';
import 'sheet_controller.dart';
import 'sheet_layout.dart';
import 'sleep_sheet.dart';
import 'speed_sheet.dart';

class FullTitle extends StatelessWidget {
  const FullTitle({super.key, required this.player});

  final PlayerController player;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    // The menu tells whether the floating lyrics are on
    listenable: Listenable.merge([player, context.read<Settings>()]),
    builder: (context, _) {
      final song = player.song;
      if (song == null) return const SizedBox.shrink();
      return Row(
        children: [
          Expanded(
            child: AnimatedSwitcher(
              duration: Durations.medium1,
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.centerLeft,
                children: [...previous, ?current],
              ),
              child: SongText(
                song,
                key: ValueKey(song.version),
                // Material 3 Expressive's emphasized title
                titleStyle: context.text.titleLarge!.copyWith(
                  fontWeight: FontWeight.w500,
                ),
                artistStyle: context.text.bodyLarge!.copyWith(
                  color: context.onPlayerDim,
                ),
              ),
            ),
          ),
          FavoriteButton(song: song),
          SongMenuButton(
            song: song,
            color: context.onPlayer,
            extra: _playerActions(context, player),
          ),
        ],
      );
    },
  );
}

/// What the player's menu has besides the song's.
List<MenuAction> _playerActions(BuildContext context, PlayerController player) {
  final settings = context.read<Settings>();
  final platform = context.read<AppPlatform>();
  final l10n = context.l10n;
  return [
    MenuAction(
      Icons.bedtime_outlined,
      l10n.sleepTimer,
      () => showSleepTimer(context, player),
    ),
    MenuAction(
      Icons.speed_rounded,
      l10n.playbackSpeed,
      () => showSpeed(context, player),
    ),
    if (platform case final AndroidPlatform platform)
      MenuAction(
        settings.floatingLyrics
            ? Icons.check_rounded
            : Icons.subtitles_outlined,
        l10n.floatingLyrics,
        platform.floatingLyrics.toggle,
      ),
  ];
}

/// The seek bar, with what is out of the ordinary between its times.
class FullSeekBar extends StatelessWidget {
  const FullSeekBar({super.key, required this.player});

  final PlayerController player;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      SeekBar(player: player),
      Positioned(
        left: Sizes.target,
        right: Sizes.target,
        // Higher than the line of the times it is centered on, for touches
        bottom: -Space.xs,
        height: context.lineHeight(context.text.bodySmall!) + Space.s,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _SpeedStatus(player: player),
            Flexible(child: _SleepStatus(player: player)),
          ],
        ),
      ),
    ],
  );
}

/// How fast the music plays, unless that is normal.
class _SpeedStatus extends StatelessWidget {
  const _SpeedStatus({required this.player});

  final PlayerController player;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: player,
    builder: (context, _) => player.speed == 1
        ? const SizedBox.shrink()
        : _Status(
            Icons.speed_rounded,
            speedLabel(player.speed),
            label: context.l10n.playbackSpeed,
            onTap: () => showSpeed(context, player),
          ),
  );
}

/// How long until the sleep timer stops the music, while it is on.
class _SleepStatus extends StatefulWidget {
  const _SleepStatus({required this.player});

  final PlayerController player;

  @override
  State<_SleepStatus> createState() => _SleepStatusState();
}

class _SleepStatusState extends State<_SleepStatus> {
  late final _clock = SlowTicker(() => setState(() {}));

  @override
  void initState() {
    super.initState();
    widget.player.addListener(_update);
    _update();
  }

  void _update() {
    _clock.step = widget.player.sleepAt == null
        ? null
        : const Duration(seconds: 1);
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.player.removeListener(_update);
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final player = widget.player;
    final at = player.sleepAt;
    if (at == null && !player.stopsAfterCurrent) return const SizedBox.shrink();
    return _Status(
      Icons.bedtime_rounded,
      at == null
          ? context.l10n.endOfThisSong
          : context.l10n.minutes(
              (at.difference(clock.now()).inSeconds / 60).ceil(),
            ),
      label: context.l10n.sleepTimer,
      onTap: () => showSleepTimer(context, player),
    );
  }
}

/// Something out of the ordinary, which leads to where it is set.
class _Status extends StatelessWidget {
  const _Status(
    this.icon,
    this.text, {
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String text;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Corner.small),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.s),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: Space.xs,
            children: [
              Accent.builder(
                builder: (context) => Icon(
                  icon,
                  size: 14,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              Flexible(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelMedium!.copyWith(
                    color: context.onPlayer,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class FullTransport extends StatelessWidget {
  const FullTransport({super.key, required this.player});

  final PlayerController player;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final large = box.maxWidth >= PlayerButtons.snugRow;
      return ListenableBuilder(
        listenable: player,
        builder: (context, _) => FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: math.max(box.maxWidth, PlayerButtons.leastRow),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: transportButtons(
                player,
                context.l10n,
                play: large
                    ? ButtonSizeVariant.large
                    : ButtonSizeVariant.medium,
                skip: large
                    ? ButtonSizeVariant.large
                    : ButtonSizeVariant.medium,
                toggle: ButtonSizeVariant.medium,
                toggleWidth: box.maxWidth >= PlayerButtons.row
                    ? IconButtonWidthVariant.standard
                    : IconButtonWidthVariant.narrow,
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// The song after this one, which leads to the rest of the queue.
class NextSong extends StatelessWidget {
  const NextSong({super.key, required this.player, required this.onTap});

  final PlayerController player;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: player,
    builder: (context, _) {
      final song = player.queue.following?.song;
      return Tooltip(
        message: context.l10n.queue,
        child: Material(
          color: context.onPlayer.withValues(alpha: 0.08),
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                Space.l,
                0,
                Space.l,
                MediaQuery.viewPaddingOf(context).bottom,
              ),
              child: Row(
                spacing: Space.m,
                children: [
                  if (song == null)
                    SizedBox.square(
                      dimension: Sizes.target,
                      child: Icon(
                        Icons.queue_music_rounded,
                        color: context.onPlayerDim,
                      ),
                    )
                  else
                    CoverBox(song, size: Sizes.target),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          song == null ? context.l10n.queue : context.l10n.next,
                          style: context.text.bodySmall!.copyWith(
                            color: context.onPlayerDim,
                          ),
                        ),
                        Text(
                          song?.title ?? context.l10n.lastSong,
                          locale: song == null ? null : songLocale(song),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodyLarge!.copyWith(
                            color: context.onPlayer,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// Over what is beside the cover: the choice of it, and the volume.
class BesideHeader extends StatelessWidget {
  const BesideHeader({
    super.key,
    required this.page,
    required this.onPage,
    required this.player,
  });

  final PlayerPage page;
  final ValueChanged<PlayerPage> onPage;
  final PlayerController player;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return LayoutBuilder(
      builder: (context, box) => Row(
        children: [
          const SizedBox(width: Space.s),
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: SegmentedButton<PlayerPage>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  foregroundColor: context.onPlayerDim,
                  selectedForegroundColor: context.onPlayer,
                  selectedBackgroundColor: context.onPlayer.withValues(
                    alpha: 0.12,
                  ),
                  side: BorderSide(
                    color: context.onPlayer.withValues(alpha: 0.24),
                  ),
                ),
                segments: [
                  ButtonSegment(
                    value: PlayerPage.queue,
                    label: Text(l10n.queue, softWrap: false),
                  ),
                  ButtonSegment(
                    value: PlayerPage.lyrics,
                    label: Text(l10n.lyrics, softWrap: false),
                  ),
                ],
                selected: {page},
                onSelectionChanged: (chosen) => onPage(chosen.single),
              ),
            ),
          ),
          if (context.read<AppPlatform>() is DesktopPlatform)
            VolumeControl(
              player: player,
              folds: true,
              room: box.maxWidth >= 400,
            ),
        ],
      ),
    );
  }
}

/// Marks the page among the others, and follows the finger from one to the next.
class PageDots extends StatelessWidget {
  const PageDots({super.key, required this.page});

  final SpringValue page;

  @override
  Widget build(BuildContext context) {
    final rest = context.onPlayer.withValues(alpha: 0.24);
    return Accent.builder(
      builder: (context) {
        final color = Theme.of(context).colorScheme.primary;
        return AnimatedBuilder(
          animation: page,
          builder: (context, _) => Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final each in PlayerPage.values)
                TabPageSelectorIndicator(
                  backgroundColor: Color.lerp(
                    rest,
                    color,
                    math.max(0, 1 - (page.value - each.place).abs()),
                  )!,
                  borderColor: color,
                  borderStyle: BorderStyle.none,
                  size: Space.s,
                ),
            ],
          ),
        );
      },
    );
  }
}
