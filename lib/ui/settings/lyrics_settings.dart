import 'dart:math' as math;

import 'package:flex_color_picker/flex_color_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../artwork/artwork.dart';
import '../../data/settings.dart';
import '../../platform/platform.dart';
import '../l10n.dart';
import '../tokens.dart';
import 'settings_tiles.dart';

/// Where lyrics come from, and how they look.
class LyricsSettings extends StatelessWidget {
  const LyricsSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<Settings>();
    final platform = context.read<AppPlatform>();
    final l10n = context.l10n;
    final size = SliderSetting(
      title: l10n.lyricsSize,
      icon: Icons.format_size_rounded,
      value: settings.lyricsScale,
      min: lyricsScales.min,
      max: lyricsScales.max,
      divisions: 14,
      label: (v) => '${(v * 100).round()}%',
      onChanged: (v) => settings.lyricsScale = v,
    );
    if (platform is! AndroidPlatform) return SettingsList(children: [size]);
    return SettingsList(
      children: [
        ListTile(
          leading: const Icon(Icons.lyrics_outlined),
          title: Text(l10n.lyricsFiles),
          subtitle: Text(
            settings.lyricsTree == null
                ? l10n.lyricsFilesHint
                : l10n.lyricsFilesChosen,
          ),
          onTap: () async {
            final tree = await platform.pickLyricsFolder();
            if (tree != null) settings.lyricsTree = tree;
          },
        ),
        SettingsHeading(l10n.player),
        size,
        SwitchListTile(
          secondary: const Icon(Icons.light_mode_outlined),
          title: Text(l10n.keepScreenOn),
          subtitle: Text(l10n.keepScreenOnHint),
          value: settings.keepScreenOn,
          onChanged: (v) => settings.keepScreenOn = v,
        ),
        SettingsHeading(l10n.floatingLyrics),
        SwitchListTile(
          secondary: const Icon(Icons.subtitles_outlined),
          title: Text(l10n.floatingLyricsHint),
          value: settings.floatingLyrics,
          onChanged: (on) => on
              ? platform.floatingLyrics.turnOn()
              : settings.floatingLyrics = false,
        ),
        if (settings.floatingLyrics) ...[
          SwitchListTile(
            secondary: const Icon(Icons.lock_outline_rounded),
            title: Text(l10n.floatingLocked),
            subtitle: Text(l10n.floatingLockedHint),
            value: settings.floatingLocked,
            onChanged: (v) => settings.floatingLocked = v,
          ),
          ListenableBuilder(
            listenable: context.read<ArtworkController>(),
            builder: (context, _) => _FloatingLook(
              settings: settings,
              cover: context.read<ArtworkController>().colors.floating,
            ),
          ),
        ],
      ],
    );
  }
}

/// The floating lyrics' size and color, with lines drawn the way the window draws them, as it is hidden while the app is open.
class _FloatingLook extends StatelessWidget {
  const _FloatingLook({required this.settings, required this.cover});

  final Settings settings;

  /// What the color is while it follows the cover.
  final Color cover;

  Color get _color => Color(settings.floatingColor ?? cover.toARGB32());

  Future<void> _pickColor(BuildContext context) async {
    final picked = await showColorPickerDialog(
      context,
      _color,
      title: Text(
        context.l10n.pickColor,
        style: Theme.of(context).textTheme.titleLarge,
      ),
      pickersEnabled: const {
        ColorPickerType.wheel: true,
        ColorPickerType.primary: false,
        ColorPickerType.accent: false,
      },
      enableShadesSelection: false,
      showColorCode: true,
    );
    settings.floatingColor = picked.toARGB32();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final color = _color;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.l, 0, Space.xl, Space.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(l10n.floatingSize),
              Expanded(
                child: Slider(
                  min: floatingLyricsSizes.min,
                  max: floatingLyricsSizes.max,
                  divisions: (floatingLyricsSizes.max - floatingLyricsSizes.min)
                      .round(),
                  label: settings.floatingSize.round().toString(),
                  value: settings.floatingSize,
                  onChanged: (v) => settings.floatingSize = v,
                ),
              ),
            ],
          ),
          Row(
            children: [
              Text(l10n.floatingColor),
              const SizedBox(width: Space.l),
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(
                        value: false,
                        label: Text(l10n.colorFromCover),
                      ),
                      ButtonSegment(value: true, label: Text(l10n.colorCustom)),
                    ],
                    selected: {settings.floatingColor != null},
                    onSelectionChanged: (picked) => settings.floatingColor =
                        picked.single ? cover.toARGB32() : null,
                  ),
                ),
              ),
            ],
          ),
          if (settings.floatingColor != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.pickColor),
              trailing: Container(
                width: Sizes.target - Space.s,
                height: Sizes.target - Space.s,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(color: colors.outlineVariant),
                ),
              ),
              onTap: () => _pickColor(context),
            ),
          const SizedBox(height: Space.l),
          Container(
            padding: const EdgeInsets.all(Space.l),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(Corner.medium),
            ),
            child: Column(
              children: [
                _FloatingLine(
                  l10n.floatingPreview,
                  size: settings.floatingSize,
                  color: color,
                ),
                _FloatingLine(
                  l10n.floatingPreviewNext,
                  size: settings.floatingSize * 0.8,
                  color: Colors.white,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FloatingLine extends StatelessWidget {
  const _FloatingLine(this.text, {required this.size, required this.color});

  final String text;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    Text line({Color? color, Paint? foreground}) => Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: size,
        height: 1.3,
        color: color,
        foreground: foreground,
      ),
    );
    Paint outline(double width, double opacity) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = width
      ..color = Colors.black.withValues(alpha: opacity);
    return Stack(
      children: [
        ExcludeSemantics(
          child: line(
            foreground: outline(size * 0.26, 0.8)
              ..maskFilter = MaskFilter.blur(BlurStyle.normal, size * 0.09),
          ),
        ),
        ExcludeSemantics(
          child: line(foreground: outline(math.max(size * 0.09, 1), 0.75)),
        ),
        line(color: color),
      ],
    );
  }
}
