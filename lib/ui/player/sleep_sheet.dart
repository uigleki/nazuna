import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../playback/player.dart';
import '../l10n.dart';
import '../panels.dart';
import '../tokens.dart';

Future<void> showSleepTimer(BuildContext context) =>
    showPanel(context, (_) => const _SleepTimer());

class _SleepTimer extends StatefulWidget {
  const _SleepTimer();

  @override
  State<_SleepTimer> createState() => _SleepTimerState();
}

class _SleepTimerState extends State<_SleepTimer> {
  late final _player = context.read<PlayerController>();
  late final Timer _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  void _set(int minutes) {
    _player.sleepIn(Duration(minutes: minutes));
    Navigator.pop(context);
  }

  Future<void> _setCustom() async {
    final minutes = await showField(
      context,
      FieldDialog<int>(
        title: context.l10n.sleepTimer,
        label: context.l10n.minutesUntilSleep,
        action: context.l10n.start,
        keyboardType: TextInputType.number,
        formatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(3),
        ],
        parse: (text) => switch (int.tryParse(text)) {
          final minutes? when minutes > 0 => minutes,
          _ => null,
        },
      ),
    );
    if (minutes != null && mounted) _set(minutes);
  }

  String _status(AppLocalizations l10n) {
    if (_player.stopsAfterCurrent) return l10n.stopsAfterThisSong;
    final at = _player.sleepAt;
    if (at == null) return l10n.sleepIdle;
    final minutes = at.difference(clock.now()).inMinutes;
    return minutes < 1 ? l10n.lessThanAMinuteLeft : l10n.minutesLeft(minutes);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final on = _player.sleepAt != null || _player.stopsAfterCurrent;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: panelInset(context)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PanelTitle(l10n.sleepTimer, inset: false),
          Text(
            _status(l10n),
            style: context.text.bodyMedium!.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: Space.l),
          Wrap(
            spacing: Space.s,
            runSpacing: Space.s,
            children: [
              for (final minutes in const [10, 20, 30, 45, 60, 90])
                ActionChip(
                  label: Text(l10n.minutes(minutes)),
                  onPressed: () => _set(minutes),
                ),
              ActionChip(label: Text(l10n.custom), onPressed: _setCustom),
              ActionChip(
                label: Text(l10n.endOfThisSong),
                onPressed: () {
                  _player.sleepAfterCurrent();
                  Navigator.pop(context);
                },
              ),
            ],
          ),
          const SizedBox(height: Space.s),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.finishLastSong),
            value: _player.sleepFinishesSong,
            onChanged: _player.stopsAfterCurrent
                ? null
                : (v) => setState(() => _player.sleepFinishesSong = v),
          ),
          if (on)
            TextButton.icon(
              onPressed: () {
                _player.cancelSleep();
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
