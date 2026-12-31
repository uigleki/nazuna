import 'package:material_ui/material_ui.dart';

import 'accent.dart';
import 'panels.dart';
import 'tokens.dart';

/// A button that opens a menu beside it on the desktop, and a sheet of the same on phones, as the app's other menus do.
/// A touch anywhere else closes the menu and still goes on to what it lands on, so a list can be scrolled at once.
class MenuButton extends StatelessWidget {
  const MenuButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.items,
  });

  final IconData icon;
  final String tooltip;
  final List<MenuAction> items;

  @override
  Widget build(BuildContext context) {
    if (!isDesktop(context)) {
      return IconButton(
        tooltip: tooltip,
        icon: Icon(icon),
        onPressed: () async {
          final chosen = await chooseAction(context, items);
          if (context.mounted) chosen?.run();
        },
      );
    }
    return AnchoredMenu(
      tooltip: tooltip,
      icon: icon,
      children: [
        for (final item in items)
          MenuItemButton(
            style: _itemStyle,
            leadingIcon: Icon(item.icon),
            onPressed: item.run,
            child: _ItemLabel(item.label),
          ),
      ],
    );
  }
}

// As tall as the song menu's items, which the desktop doesn't make denser
final _itemStyle = MenuItemButton.styleFrom(
  visualDensity: VisualDensity.standard,
);

/// Opens [children] in a menu below the button.
class AnchoredMenu extends StatelessWidget {
  const AnchoredMenu({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.children,
  });

  final String tooltip;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Accent(
    child: MenuAnchor(
      useRootOverlay: true,
      menuChildren: children,
      builder: (context, controller, _) => IconButton(
        tooltip: tooltip,
        icon: Icon(icon),
        onPressed: () =>
            controller.isOpen ? controller.close() : controller.open(),
      ),
    ),
  );
}

/// The title above some [MenuChoice]s.
class MenuHeading extends StatelessWidget {
  const MenuHeading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: Space.m, vertical: Space.s),
    child: Text(
      text,
      style: context.text.labelMedium!.copyWith(
        color: Theme.of(context).colorScheme.primary,
      ),
    ),
  );
}

/// One of a few choices in an [AnchoredMenu], marked when it is the [current] one.
class MenuChoice extends StatelessWidget {
  const MenuChoice(
    this.label, {
    super.key,
    required this.current,
    required this.onChosen,
  });

  final String label;
  final bool current;
  final VoidCallback onChosen;

  @override
  Widget build(BuildContext context) => RadioMenuButton<bool>(
    style: _itemStyle,
    value: true,
    groupValue: current,
    onChanged: (_) => onChosen(),
    child: _ItemLabel(label),
  );
}

class _ItemLabel extends StatelessWidget {
  const _ItemLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 280),
    child: Text(text),
  );
}

/// One entry of a menu.
class MenuAction {
  const MenuAction(this.icon, this.label, this.run);

  final IconData icon;
  final String label;
  final VoidCallback run;
}

/// Offers [actions] in a sheet or a dialog, under [header], and returns the one chosen.
Future<MenuAction?> chooseAction(
  BuildContext context,
  List<MenuAction> actions, {
  Widget? header,
  Locale? locale,
}) => showPanel(
  context,
  (context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      ?header,
      for (final action in actions)
        ListTile(
          leading: Icon(action.icon),
          title: Text(
            action.label,
            locale: locale,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          onTap: () => Navigator.pop(context, action),
        ),
    ],
  ),
);
