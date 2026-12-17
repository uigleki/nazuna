import 'package:material_ui/material_ui.dart';

/// A button that opens a menu beside it. A touch anywhere else closes the menu
/// and still goes on to what it lands on, so a list can be scrolled at once.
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
  Widget build(BuildContext context) => MenuAnchor(
    useRootOverlay: true,
    menuChildren: [
      for (final item in items)
        MenuItemButton(
          leadingIcon: item.icon == null && !item.checkable
              ? null
              : Icon(item.checked ? Icons.check_rounded : item.icon, size: 20),
          onPressed: item.onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 140, maxWidth: 280),
            child: Text(item.label),
          ),
        ),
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
    : checkable = false,
      checked = false;

  /// One of several choices, marked when it is the one in use.
  const MenuEntry.choice(this.label, this.onPressed, {required this.checked})
    : icon = null,
      checkable = true;

  final String label;
  final VoidCallback onPressed;
  final IconData? icon;
  final bool checkable;
  final bool checked;
}
