import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../playback/player.dart';
import '../l10n.dart';
import '../panels.dart';
import '../tokens.dart';

Future<void> showSpeed(BuildContext context) =>
    showPanel(context, (_) => const _Speed());

/// [speed] without the zeros it does not need, such as 1.5×.
String speedLabel(double speed) =>
    '${speed.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')}×';

class _Speed extends StatelessWidget {
  const _Speed();

  static const _choices = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerController>();
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: panelInset(context)),
      child: ListenableBuilder(
        listenable: player,
        builder: (context, _) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PanelTitle(context.l10n.playbackSpeed, inset: false),
            Row(
              spacing: Space.s,
              children: [
                Expanded(
                  child: Slider(
                    padding: EdgeInsets.zero,
                    min: PlayerController.slowest,
                    max: PlayerController.fastest,
                    divisions: 30,
                    semanticFormatterCallback: speedLabel,
                    value: player.speed,
                    onChanged: (v) => player.speed = v,
                  ),
                ),
                SizedBox(
                  width: MediaQuery.textScalerOf(context).scale(Sizes.target),
                  child: Text(
                    speedLabel(player.speed),
                    softWrap: false,
                    textAlign: TextAlign.end,
                    style: context.text.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.l),
            Wrap(
              spacing: Space.xs,
              runSpacing: Space.xs,
              children: [
                for (final speed in _choices)
                  ChoiceChip(
                    label: Text(speedLabel(speed)),
                    // All in one line on a phone
                    labelPadding: EdgeInsets.zero,
                    showCheckmark: false,
                    selected: player.speed == speed,
                    onSelected: (_) => player.speed = speed,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
