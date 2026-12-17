import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../playback/player.dart';
import 'l10n.dart';
import 'song_actions.dart';

Future<void> showSleepTimer(BuildContext context, PlayerController player) =>
    showPanel(context, (_) => _SleepTimer(player: player));

class _SleepTimer extends StatefulWidget {
  const _SleepTimer({required this.player});

  final PlayerController player;

  @override
  State<_SleepTimer> createState() => _SleepTimerState();
}

class _SleepTimerState extends State<_SleepTimer> {
  late bool _finish = widget.player.sleepFinishesSong;
  late final Timer _clock = Timer.periodic(
    const Duration(seconds: 1),
    (_) => setState(() {}),
  );

  @override
  void initState() {
    super.initState();
    _clock.isActive;
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  void _set(Duration delay, {bool? finish}) {
    widget.player.sleepIn(delay, finishSong: finish ?? _finish);
    Navigator.pop(context);
  }

  String _status(AppLocalizations l10n) {
    if (widget.player.stopsAfterCurrent) return l10n.stopsAfterThisSong;
    final at = widget.player.sleepAt;
    if (at == null) return l10n.sleepIdle;
    final minutes = at.difference(DateTime.now()).inMinutes;
    return minutes < 1 ? l10n.lessThanAMinuteLeft : l10n.minutesLeft(minutes);
  }

  @override
  Widget build(BuildContext context) {
    final player = widget.player;
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final on = player.sleepAt != null || player.stopsAfterCurrent;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.sleepTimer, style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            _status(l10n),
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final minutes in const [10, 20, 30, 45, 60, 90])
                ActionChip(
                  label: Text(l10n.minutes(minutes)),
                  onPressed: () => _set(Duration(minutes: minutes)),
                ),
              ActionChip(
                label: Text(l10n.endOfThisSong),
                onPressed: () => _set(Duration.zero, finish: true),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.finishCurrentSong),
            value: _finish,
            onChanged: (v) => setState(() => _finish = v),
          ),
          if (on)
            TextButton.icon(
              onPressed: () {
                player.cancelSleep();
                Navigator.pop(context);
              },
              icon: const Icon(Icons.timer_off_outlined),
              label: Text(l10n.turnOff),
            ),
        ],
      ),
    );
  }
}
