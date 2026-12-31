import 'package:material_ui/material_ui.dart';

import '../above_player.dart';
import '../accent.dart';
import '../panels.dart';
import '../tokens.dart';

/// A page of settings.
class SettingsScaffold extends StatelessWidget {
  const SettingsScaffold({
    super.key,
    required this.title,
    required this.body,
    this.beside = false,
  });

  final String title;
  final Widget body;

  /// Shown beside the list it was chosen from, so there is nothing to go back to.
  final bool beside;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title), automaticallyImplyLeading: !beside),
    body: Accent.builder(
      builder: (context) {
        final colors = Theme.of(context).colorScheme;
        return ListTileTheme.merge(
          selectedColor: colors.onSecondaryContainer,
          selectedTileColor: colors.secondaryContainer,
          child: body,
        );
      },
    ),
  );
}

/// Settings from the top of a page down, clear of the player.
class SettingsList extends StatelessWidget {
  const SettingsList({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.topStart,
    // Material 3's widest pane of the medium window class, past which lines of settings grow too long to read.
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 840),
      child: ListView(
        padding: EdgeInsets.only(bottom: bottomInset(context)),
        children: children,
      ),
    ),
  );
}

String signedDecibels(double db) {
  final text = db.toStringAsFixed(db.roundToDouble() == db ? 0 : 1);
  return db > 0 ? '+$text' : text;
}

/// A setting on a range, set once the slider is let go, since the whole app follows every change.
class SliderSetting extends StatefulWidget {
  const SliderSetting({
    super.key,
    required this.title,
    required this.icon,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.label,
    required this.onChanged,
    this.enabled = true,
  });

  final String title;
  final IconData icon;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String Function(double value) label;
  final bool enabled;
  final ValueChanged<double> onChanged;

  @override
  State<SliderSetting> createState() => _SliderSettingState();
}

class _SliderSettingState extends State<SliderSetting> {
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final value = _dragging ?? widget.value;
    final label = widget.label(value);
    return ListTile(
      enabled: widget.enabled,
      leading: Icon(widget.icon),
      title: Row(
        children: [
          Expanded(child: Text(widget.title)),
          Text(label, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
      subtitle: SliderTheme(
        data: SliderTheme.of(context)
            .copyWith(tickMarkShape: SliderTickMarkShape.noTickMark),
        child: Slider(
          min: widget.min,
          max: widget.max,
          divisions: widget.divisions,
          label: label,
          semanticFormatterCallback: widget.label,
          // A tap would also set it where a finger rests before it scrolls the page
          allowedInteraction: SliderInteraction.slideOnly,
          value: value,
          onChanged: widget.enabled
              ? (v) => setState(() => _dragging = v)
              : null,
          onChangeEnd: (v) {
            setState(() => _dragging = null);
            widget.onChanged(v);
          },
        ),
      ),
    );
  }
}

/// A setting with a few values, which shows the one it has.
class ChoiceSetting<T> extends StatelessWidget {
  const ChoiceSetting({
    super.key,
    required this.title,
    required this.icon,
    required this.value,
    required this.choices,
    required this.onChanged,
    this.locales = const {},
  });

  final String title;
  final IconData icon;
  final T value;
  final Map<T, String> choices;
  final ValueChanged<T> onChanged;

  /// The languages labels are written in, where they differ from the app's.
  final Map<T, Locale> locales;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon),
    title: Text(title),
    subtitle: Text(choices[value]!, locale: locales[value]),
    onTap: () => showPanel<void>(
      context,
      (context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PanelTitle(title),
          for (final MapEntry(key: choice, value: label) in choices.entries)
            ListTile(
              title: Text(label, locale: locales[choice]),
              selected: choice == value,
              trailing: choice == value
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: () {
                Navigator.pop(context);
                onChanged(choice);
              },
            ),
        ],
      ),
    ),
  );
}

class SettingsHeading extends StatelessWidget {
  const SettingsHeading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(Space.l, Space.xl, Space.l, Space.s),
    child: Text(
      text,
      style: context.text.titleSmall!.copyWith(
        color: Theme.of(context).colorScheme.primary,
      ),
    ),
  );
}
