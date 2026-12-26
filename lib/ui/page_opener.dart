import 'package:material_ui/material_ui.dart';

/// Opens pages from anywhere, including from the player above them.
class PageOpener extends InheritedWidget {
  const PageOpener({super.key, required this.open, required super.child});

  final void Function(Widget page) open;

  static void Function(Widget page) of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<PageOpener>()!.open;

  @override
  bool updateShouldNotify(PageOpener oldWidget) => false;
}
