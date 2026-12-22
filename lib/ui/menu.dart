import 'package:material_ui/material_ui.dart';

import 'song_actions.dart';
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
  final List<MenuEntry> items;

  @override
  Widget build(BuildContext context) {
    if (!isDesktop(context)) {
      return IconButton(
        tooltip: tooltip,
        icon: Icon(icon),
        onPressed: () => _showSheet(context),
      );
    }
    return _menu();
  }

  /// The title of the group that starts with item [i], if one does.
  String? _groupAt(int i) {
    final group = items[i].group;
    return i > 0 && items[i - 1].group == group ? null : group;
  }

  Future<void> _showSheet(BuildContext context) async {
    final chosen = await showPanel<MenuEntry>(
      context,
      (context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, item) in items.indexed) ...[
            if (_groupAt(i) case final group?) ...[
              if (i > 0) const SizedBox(height: Space.l),
              PanelTitle(group),
            ],
            ListTile(
              leading: item.icon == null ? null : Icon(item.icon),
              title: Text(item.label),
              selected: item.checked,
              trailing: item.checked ? const Icon(Icons.check_rounded) : null,
              onTap: () => Navigator.pop(context, item),
            ),
          ],
        ],
      ),
    );
    if (context.mounted) chosen?.onPressed();
  }

  Widget _menu() => MenuAnchor(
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
              child: Text(group, style: context.text.titleSmall),
            ),
          ),
        ],
        MenuItemButton(
          // As tall as the song menu's items, which the desktop doesn't make denser
          style: MenuItemButton.styleFrom(
            visualDensity: VisualDensity.standard,
          ),
          leadingIcon: item.icon == null && !item.checkable
              ? null
              : Icon(item.checked ? Icons.check_rounded : item.icon),
          onPressed: item.onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 280),
            child: Text(item.label),
          ),
        ),
      ],
    ],
    builder: (context, controller, _) => IconButton(
      tooltip: tooltip,
      icon: Icon(icon),
      onPressed: () =>
          controller.isOpen ? controller.close() : controller.open(),
    ),
  );
}

class MenuEntry {
  const MenuEntry(this.label, this.onPressed, {this.icon})
    : group = null,
      checkable = false,
      checked = false;

  /// One of the choices of a [group], marked when it is the one in use.
  const MenuEntry.choice(
    this.label,
    this.onPressed, {
    required String this.group,
    required this.checked,
  }) : icon = null,
       checkable = true;

  final String label;
  final VoidCallback onPressed;
  final IconData? icon;

  /// The title above the choices it belongs to.
  final String? group;
  final bool checkable;
  final bool checked;
}
