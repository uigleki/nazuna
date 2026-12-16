import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../playback/player.dart';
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

  String get _status {
    if (widget.player.stopsAfterCurrent) return 'Stops after this song';
    final at = widget.player.sleepAt;
    if (at == null) return 'Stop playing after a while';
    final left = at.difference(DateTime.now());
    final minutes = left.inMinutes;
    return minutes < 1
        ? 'Less than a minute left'
        : minutes == 1
        ? '1 minute left'
        : '$minutes minutes left';
  }

  @override
  Widget build(BuildContext context) {
    final player = widget.player;
    final theme = Theme.of(context);
    final on = player.sleepAt != null || player.stopsAfterCurrent;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Sleep timer', style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            _status,
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final minutes in const [10, 20, 30, 45, 60, 90])
                ActionChip(
                  label: Text('$minutes min'),
                  onPressed: () => _set(Duration(minutes: minutes)),
                ),
              ActionChip(
                label: const Text('End of this song'),
                onPressed: () => _set(Duration.zero, finish: true),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Finish the current song'),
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
              label: const Text('Turn off'),
            ),
        ],
      ),
    );
  }
}
