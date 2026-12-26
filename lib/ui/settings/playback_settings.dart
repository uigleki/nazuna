import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/settings.dart';
import '../../library/loudness.dart';
import '../../platform/platform.dart';
import '../../playback/player.dart';
import '../l10n.dart';
import '../song_actions.dart';
import 'equalizer_view.dart';
import 'settings_tiles.dart';

/// How songs sound.
class PlaybackSettings extends StatelessWidget {
  const PlaybackSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<Settings>();
    final gain = settings.replayGain;
    final on = gain.mode != ReplayGainMode.off;
    final l10n = context.l10n;
    return SettingsList(
      children: [
        SwitchListTile(
          secondary: const Icon(Icons.blur_linear_rounded),
          title: Text(l10n.fadeOnPause),
          subtitle: Text(l10n.fadeOnPauseHint),
          value: settings.fades,
          onChanged: (v) => settings.fades = v,
        ),
        SwitchListTile(
          secondary: const Icon(Icons.fast_forward_rounded),
          title: Text(l10n.skipSilence),
          subtitle: Text(l10n.skipSilenceHint),
          value: settings.skipSilence,
          onChanged: (v) => settings.skipSilence = v,
        ),
        ListTile(
          leading: const Icon(Icons.graphic_eq_rounded),
          title: Text(l10n.equalizer),
          subtitle: Text(
            settings.equalizer.on
                ? presetName(l10n, settings.equalizer.preset)
                : l10n.off,
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => PageOpener.of(context)(
            SettingsScaffold(
              title: l10n.equalizer,
              body: const SettingsList(children: [EqualizerView()]),
            ),
          ),
        ),
        SettingsHeading(l10n.replayGain),
        ChoiceSetting(
          title: l10n.replayGainMode,
          icon: Icons.equalizer_rounded,
          value: gain.mode,
          choices: {
            ReplayGainMode.off: l10n.off,
            ReplayGainMode.track: l10n.replayGainTrack,
            ReplayGainMode.album: l10n.replayGainAlbum,
          },
          onChanged: (mode) => settings.replayGain = gain.copyWith(mode: mode),
        ),
        SliderSetting(
          title: l10n.preamp,
          icon: Icons.volume_up_rounded,
          value: gain.preamp,
          min: -replayGainRange,
          max: replayGainRange,
          divisions: (replayGainRange * 4).round(),
          label: (db) => l10n.decibels(signedDecibels(db)),
          enabled: on,
          onChanged: (db) => settings.replayGain = gain.copyWith(preamp: db),
        ),
        SliderSetting(
          title: l10n.untaggedGain,
          icon: Icons.label_off_outlined,
          value: gain.untagged,
          min: -replayGainRange,
          max: replayGainRange,
          divisions: (replayGainRange * 4).round(),
          label: (db) => l10n.decibels(signedDecibels(db)),
          enabled: on,
          onChanged: (db) => settings.replayGain = gain.copyWith(untagged: db),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.vertical_align_top_rounded),
          title: Text(l10n.preventClipping),
          subtitle: Text(l10n.preventClippingHint),
          value: gain.preventClipping,
          onChanged: on
              ? (v) => settings.replayGain = gain.copyWith(preventClipping: v)
              : null,
        ),
        if (context.read<AppPlatform>() is DesktopPlatform) ...[
          SettingsHeading(l10n.output),
          ValueListenableBuilder(
            valueListenable: context.read<PlayerController>().outputs,
            builder: (context, outputs, _) {
              final output = settings.output;
              return ChoiceSetting(
                title: l10n.outputDevice,
                icon: Icons.speaker_rounded,
                value: output,
                choices: {
                  null: l10n.followSystem,
                  for (final o in outputs) o.name: o.description,
                  if (output != null && !outputs.any((o) => o.name == output))
                    output: l10n.outputMissing(output),
                },
                onChanged: (name) => settings.output = name,
              );
            },
          ),
        ],
      ],
    );
  }
}
