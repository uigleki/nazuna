import 'package:material_ui/material_ui.dart';

import 'accent.dart';
import 'panels.dart';
import 'player/sheet_layout.dart';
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
    return _menu();
  }

  /// The title of the group that starts with item [i], if one does.
  String? _groupAt(int i) {
    final group = items[i].group;
    return i > 0 && items[i - 1].group == group ? null : group;
  }

  // As tall as the song menu's items, which the desktop doesn't make denser
  static final _itemStyle = MenuItemButton.styleFrom(
    visualDensity: VisualDensity.standard,
  );

  static Widget _label(MenuAction item) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 280),
    child: Text(item.label),
  );

  Widget _menu() => Accent(
    child: MenuAnchor(
      useRootOverlay: true,
      menuChildren: [
        for (final (i, item) in items.indexed) ...[
          if (_groupAt(i) case final group?) ...[
            if (i > 0) const Divider(),
            Builder(
              builder: (context) => Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Space.m,
                  vertical: Space.s,
                ),
                child: Text(
                  group,
                  style: context.text.labelMedium!.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
            ),
          ],
          if (item.group == null)
            MenuItemButton(
              style: _itemStyle,
              leadingIcon: Icon(item.icon),
              onPressed: item.run,
              child: _label(item),
            )
          else
            RadioMenuButton<bool>(
              style: _itemStyle,
              value: true,
              groupValue: item.checked,
              onChanged: (_) => item.run(),
              child: _label(item),
            ),
        ],
      ],
      builder: (context, controller, _) => IconButton(
        tooltip: tooltip,
        icon: Icon(icon),
        onPressed: () =>
            controller.isOpen ? controller.close() : controller.open(),
      ),
    ),
  );
}

/// One entry of a menu.
class MenuAction {
  const MenuAction(IconData this.icon, this.label, this.run)
    : group = null,
      checked = false;

  /// One of the choices of a [group], marked when it is the one in use.
  const MenuAction.choice(
    this.label,
    this.run, {
    required String this.group,
    required this.checked,
  }) : icon = null;

  final IconData? icon;
  final String label;
  final VoidCallback run;

  /// The title above the choices it belongs to.
  final String? group;
  final bool checked;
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
