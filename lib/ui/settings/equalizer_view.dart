import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/settings.dart';
import '../../playback/equalizer.dart';
import '../../playback/player.dart';
import '../l10n.dart';
import '../tokens.dart';
import 'settings_tiles.dart';

String presetName(AppLocalizations l10n, EqualizerPreset? preset) =>
    switch (preset) {
      null => l10n.custom,
      EqualizerPreset.flat => l10n.presetFlat,
      EqualizerPreset.bass => l10n.presetBass,
      EqualizerPreset.treble => l10n.presetTreble,
      EqualizerPreset.vocal => l10n.presetVocal,
      EqualizerPreset.rock => l10n.presetRock,
      EqualizerPreset.pop => l10n.presetPop,
      EqualizerPreset.electronic => l10n.presetElectronic,
      EqualizerPreset.jazz => l10n.presetJazz,
      EqualizerPreset.classical => l10n.presetClassical,
    };

/// The bands, with presets for them.
class EqualizerView extends StatefulWidget {
  const EqualizerView({super.key});

  @override
  State<EqualizerView> createState() => _EqualizerViewState();
}

class _EqualizerViewState extends State<EqualizerView> {
  /// The gains while a band is dragged, which only the engine hears of.
  List<double>? _dragging;

  void _keep(Equalizer equalizer) {
    _dragging = null;
    context.read<Settings>().equalizer = equalizer;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final kept = context.watch<Settings>().equalizer;
    final gains = _dragging ?? kept.gains;
    final shown = kept.copyWith(gains: gains);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          secondary: const Icon(Icons.graphic_eq_rounded),
          title: Text(l10n.equalizerOn),
          subtitle: Text(l10n.equalizerHint),
          value: kept.on,
          onChanged: (on) => _keep(kept.copyWith(on: on)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.l,
            vertical: Space.s,
          ),
          child: Wrap(
            spacing: Space.s,
            runSpacing: Space.s,
            children: [
              for (final preset in EqualizerPreset.values)
                ChoiceChip(
                  label: Text(presetName(l10n, preset)),
                  selected: shown.preset == preset,
                  onSelected: (_) =>
                      _keep(Equalizer(on: true, gains: preset.gains)),
                ),
              if (shown.preset == null)
                ChoiceChip(
                  label: Text(l10n.custom),
                  selected: true,
                  onSelected: (_) {},
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.s, Space.s, Space.s, 0),
          // Sliders five targets long, between their labels
          child: SizedBox(
            height: 5 * Sizes.target + 2 * Space.xxl,
            child: Row(
              children: [
                for (final (i, band) in equalizerBands.indexed)
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          signedDecibels(gains[i]),
                          style: context.text.bodySmall!.copyWith(
                            color: colors.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        Expanded(
                          child: RotatedBox(
                            quarterTurns: 3,
                            child: SliderTheme(
                              data: SliderThemeData(
                                tickMarkShape: SliderTickMarkShape.noTickMark,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: Space.m,
                                ),
                              ),
                              child: Slider(
                                value: gains[i],
                                min: -equalizerRange,
                                max: equalizerRange,
                                divisions: (equalizerRange * 4).round(),
                                semanticFormatterCallback: (v) =>
                                    '$band Hz ${l10n.decibels(signedDecibels(v))}',
                                onChanged: (v) {
                                  final next = [...gains]..[i] = v;
                                  setState(() => _dragging = next);
                                  context
                                      .read<PlayerController>()
                                      .previewEqualizer(
                                        Equalizer(on: true, gains: next),
                                      );
                                },
                                onChangeEnd: (v) => _keep(
                                  Equalizer(
                                    on: true,
                                    gains: [...gains]..[i] = v,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Text(
                          band < 1000 ? '$band' : '${band ~/ 1000}k',
                          style: context.text.bodySmall!.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.s,
            Space.s,
            Space.s,
            Space.l,
          ),
          child: TextButton.icon(
            onPressed: shown.preset == EqualizerPreset.flat
                ? null
                : () => _keep(kept.copyWith(gains: EqualizerPreset.flat.gains)),
            icon: const Icon(Icons.restart_alt_rounded),
            label: Text(l10n.reset),
          ),
        ),
      ],
    );
  }
}
