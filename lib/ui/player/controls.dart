import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart' hide RepeatMode;
import 'package:provider/provider.dart';

import '../../data/collections.dart';
import '../../model/repeat_mode.dart';
import '../../model/song.dart';
import '../../playback/player.dart';
import '../accent.dart';
import '../l10n.dart';
import '../theme.dart';
import '../tint.dart';
import 'sheet_layout.dart';

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.size});

  final ButtonSizeVariant size;

  @override
  Widget build(BuildContext context) {
    final playing = context.select((PlayerController p) => p.playing);
    return Accent.builder(
      builder: (context) => IconButton.filled(
        tooltip: playing ? context.l10n.pause : context.l10n.play,
        onPressed: context.read<PlayerController>().toggle,
        isSelected: playing,
        style: IconButton.styleFrom(
          sizeVariant: size,
          visualDensity: VisualDensity.standard,
          foregroundColor: Theme.of(context).colorScheme.onPrimary,
          backgroundColor: Theme.of(context).colorScheme.primary,
        ),
        icon: AnimatedSwitcher(
          duration: Durations.short4,
          transitionBuilder: (child, animation) => ScaleTransition(
            scale: Tween(begin: 0.6, end: 1.0).animate(animation),
            child: FadeTransition(opacity: animation, child: child),
          ),
          child: Icon(
            playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
            key: ValueKey(playing),
          ),
        ),
      ),
    );
  }
}

class PlayerIcon extends StatelessWidget {
  const PlayerIcon(
    this.icon, {
    super.key,
    required this.label,
    required this.onPressed,
    this.size = ButtonSizeVariant.small,
    this.width = IconButtonWidthVariant.standard,
    this.on,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final ButtonSizeVariant size;
  final IconButtonWidthVariant width;

  /// Whether a toggle is on.
  /// Null for plain buttons.
  final bool? on;

  @override
  Widget build(BuildContext context) {
    final on = this.on;
    final ink = context.onPlayer;
    return IconButton(
      tooltip: label,
      onPressed: onPressed,
      isSelected: on,
      style: IconButton.styleFrom(
        sizeVariant: size,
        iconButtonWidth: width,
        foregroundColor: ink,
      ),
      icon: on != null
          ? _ToggleIcon(icon, on: on, ink: ink)
          : Tint(
              scheme: Theme.of(context).colorScheme,
              color: onPressed == null ? ink.withValues(alpha: 0.38) : ink,
              builder: (_, color) => Icon(icon, color: color),
            ),
    );
  }
}

/// Takes the color of the cover while on, over a dot that tells so without an eye for color.
class _ToggleIcon extends StatelessWidget {
  const _ToggleIcon(this.icon, {required this.on, required this.ink});

  final IconData icon;
  final bool on;

  /// The color of plain buttons.
  final Color ink;

  static const _dot = 5.0;

  @override
  Widget build(BuildContext context) {
    final off = ink.withValues(alpha: 0.5);
    return Accent.builder(
      builder: (context) {
        final accent = Theme.of(context).colorScheme.primary;
        return TweenAnimationBuilder(
          tween: Tween<double>(end: on ? 1 : 0),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : Durations.short4,
          curve: Curves.easeOut,
          builder: (context, lit, _) => Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Icon(icon, color: Color.lerp(off, accent, lit)),
              Positioned(
                bottom: -_dot - 2,
                child: Transform.scale(
                  scale: lit,
                  child: SizedBox.square(
                    dimension: _dot,
                    child: DecoratedBox(
                      decoration: ShapeDecoration(
                        shape: const CircleBorder(),
                        color: accent,
                      ),
                    ),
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

class ShuffleButton extends StatelessWidget {
  const ShuffleButton({
    super.key,
    this.size = ButtonSizeVariant.small,
    this.width = IconButtonWidthVariant.standard,
  });

  final ButtonSizeVariant size;
  final IconButtonWidthVariant width;

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerController>();
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final on = player.queue.shuffle;
        return PlayerIcon(
          Icons.shuffle_rounded,
          label: on ? context.l10n.shuffleOn : context.l10n.shuffleOff,
          size: size,
          width: width,
          on: on,
          onPressed: () => player.shuffle = !on,
        );
      },
    );
  }
}

class RepeatButton extends StatelessWidget {
  const RepeatButton({
    super.key,
    this.size = ButtonSizeVariant.small,
    this.width = IconButtonWidthVariant.standard,
  });

  final ButtonSizeVariant size;
  final IconButtonWidthVariant width;

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerController>();
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final repeat = player.queue.repeat;
        return PlayerIcon(
          repeat == RepeatMode.one
              ? Icons.repeat_one_rounded
              : Icons.repeat_rounded,
          label: switch (repeat) {
            RepeatMode.off => context.l10n.repeatOff,
            RepeatMode.all => context.l10n.repeatAll,
            RepeatMode.one => context.l10n.repeatOne,
          },
          size: size,
          width: width,
          on: repeat != RepeatMode.off,
          onPressed: player.cycleRepeat,
        );
      },
    );
  }
}

/// Shuffle, previous, play, next and repeat in a row.
class TransportButtons extends StatelessWidget {
  const TransportButtons({
    super.key,
    required this.play,
    required this.skip,
    required this.toggle,
    this.toggleWidth = IconButtonWidthVariant.standard,
    this.alignment = MainAxisAlignment.center,
  });

  final ButtonSizeVariant play;
  final ButtonSizeVariant skip;

  /// The size of shuffle and repeat.
  final ButtonSizeVariant toggle;
  final IconButtonWidthVariant toggleWidth;
  final MainAxisAlignment alignment;

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerController>();
    final l10n = context.l10n;
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) => Row(
        mainAxisAlignment: alignment,
        children: [
          ShuffleButton(size: toggle, width: toggleWidth),
          PlayerIcon(
            Icons.skip_previous_rounded,
            label: l10n.previous,
            size: skip,
            width: IconButtonWidthVariant.narrow,
            onPressed: player.song == null ? null : player.previous,
          ),
          _PlayButton(size: play),
          PlayerIcon(
            Icons.skip_next_rounded,
            label: l10n.next,
            size: skip,
            width: IconButtonWidthVariant.narrow,
            onPressed: player.queue.following == null ? null : player.next,
          ),
          RepeatButton(size: toggle, width: toggleWidth),
        ],
      ),
    );
  }
}

class FavoriteButton extends StatelessWidget {
  const FavoriteButton({super.key, required this.song});

  final Song? song;

  @override
  Widget build(BuildContext context) {
    final collections = context.read<Collections>();
    return ListenableBuilder(
      listenable: collections,
      builder: (context, _) {
        final song = this.song;
        final on = song != null && collections.isFavorite(song);
        return Accent.builder(
          builder: (context) => IconButton(
            tooltip: on
                ? context.l10n.removeFromFavorites
                : context.l10n.addToFavorites,
            onPressed: song == null
                ? null
                : () => collections.toggleFavorite(song),
            icon: IconTheme.merge(
              // From outside of the button, which fades the theme within it
              data: IconThemeData(color: Theme.of(context).colorScheme.primary),
              child: AnimatedSwitcher(
                duration: Durations.medium1,
                switchInCurve: Curves.easeOutBack,
                transitionBuilder: (child, animation) =>
                    ScaleTransition(scale: animation, child: child),
                child: Icon(
                  on ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                  key: ValueKey(on),
                  color: on
                      ? null
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

const volumeWidth = 160.0;

class VolumeControl extends StatefulWidget {
  const VolumeControl({super.key, this.folds = false, this.room = true});

  /// Whether the slider only shows while pointed at or focused.
  final bool folds;

  /// Whether the slider fits when unfolded.
  final bool room;

  @override
  State<VolumeControl> createState() => _VolumeControlState();
}

class _VolumeControlState extends State<VolumeControl> {
  bool _hovered = false;
  bool _focused = false;

  /// A drag may leave the control.
  bool _held = false;

  late final _player = context.read<PlayerController>();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _player,
    builder: (context, _) {
      final volume = _player.volume;
      final button = PlayerIcon(
        volume == 0
            ? Icons.volume_off_rounded
            : volume < 0.5
            ? Icons.volume_down_rounded
            : Icons.volume_up_rounded,
        label: volume == 0 ? context.l10n.unmute : context.l10n.mute,
        onPressed: _player.toggleMute,
      );
      final slider = _VolumeSlider(
        onHeld: (held) => setState(() => _held = held),
      );
      return Listener(
        onPointerSignal: (event) {
          if (event is! PointerScrollEvent) return;
          GestureBinding.instance.pointerSignalResolver.register(
            event,
            (_) =>
                _player.setVolume(_player.volume - event.scrollDelta.dy / 1000),
          );
        },
        child: !widget.folds
            ? Row(mainAxisSize: MainAxisSize.min, children: [button, slider])
            : Focus(
                canRequestFocus: false,
                skipTraversal: true,
                onFocusChange: (on) => setState(() => _focused = on),
                child: MouseRegion(
                  onEnter: (_) => setState(() => _hovered = true),
                  onExit: (_) => setState(() => _hovered = false),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClipRect(
                        child: AnimatedAlign(
                          alignment: AlignmentDirectional.centerEnd,
                          widthFactor:
                              widget.room && (_hovered || _focused || _held)
                              ? 1
                              : 0,
                          duration: Durations.short4,
                          curve: Curves.easeOutCubic,
                          child: slider,
                        ),
                      ),
                      button,
                    ],
                  ),
                ),
              ),
      );
    },
  );
}

class _VolumeSlider extends StatelessWidget {
  const _VolumeSlider({required this.onHeld});

  final ValueChanged<bool> onHeld;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: volumeWidth,
    child: Accent(
      child: SliderTheme(
        data: SliderTheme.of(context).copyWith(
          inactiveTrackColor: context.onPlayer.withValues(alpha: 0.24),
          trackHeight: 8,
          thumbSize: WidgetStateProperty.resolveWith(
            (states) => Size(states.contains(WidgetState.pressed) ? 2 : 4, 24),
          ),
        ),
        child: Slider(
          value: context.select((PlayerController p) => p.volume),
          onChanged: context.read<PlayerController>().setVolume,
          onChangeStart: (_) => onHeld(true),
          onChangeEnd: (_) => onHeld(false),
          semanticFormatterCallback: (v) =>
              context.l10n.volumePercent((v * 100).round()),
        ),
      ),
    ),
  );
}

/// A part with a height of its own, whose text grows only as far as that does.
class ClampedBar extends StatelessWidget {
  const ClampedBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: MediaQuery.withClampedTextScaling(
      maxScaleFactor: SheetLayout.largestText(MediaQuery.sizeOf(context)),
      child: child,
    ),
  );
}
