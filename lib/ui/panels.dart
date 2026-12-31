import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'accent.dart';
import 'l10n.dart';
import 'tokens.dart';

/// Opens what [context] asks for in the theme of the app, even from the player, whose own knows no pure black.
BuildContext outsidePlayer(BuildContext context) =>
    Navigator.of(context, rootNavigator: true).context;

/// A bottom sheet on phones and a dialog on the desktop.
Future<T?> showPanel<T>(BuildContext context, WidgetBuilder builder) {
  if (isDesktop(context)) {
    return showDialog<T>(
      context: outsidePlayer(context),
      builder: (context) => Dialog(
        // Material 3's widest basic dialog
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.only(top: Space.xl),
            child: _PanelBody(builder: builder),
          ),
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: outsidePlayer(context),
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => Padding(
      padding: EdgeInsets.only(
        bottom:
            MediaQuery.viewInsetsOf(context).bottom +
            MediaQuery.viewPaddingOf(context).bottom,
      ),
      child: _PanelBody(builder: builder),
    ),
  );
}

/// The inset of what a panel holds: a dialog's on the desktop, and the window margin of a phone in a sheet.
double panelInset(BuildContext context) =>
    isDesktop(context) ? Space.xl : WindowClass.compact.margin;

class _PanelBody extends StatelessWidget {
  const _PanelBody({required this.builder});

  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    final inset = panelInset(context);
    return ListTileTheme.merge(
      contentPadding: EdgeInsets.symmetric(horizontal: inset),
      child: SingleChildScrollView(
        padding: EdgeInsets.only(bottom: inset),
        child: Accent.builder(builder: builder),
      ),
    );
  }
}

/// A panel's headline: a dialog's, or a sheet's title.
class PanelTitle extends StatelessWidget {
  const PanelTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final side = panelInset(context);
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(side, 0, side, Space.l),
      child: Text(
        text,
        style: isDesktop(context)
            ? context.text.headlineSmall
            : context.text.titleLarge,
      ),
    );
  }
}

/// What a panel holds under its [title], inset as that is.
class InsetPanel extends StatelessWidget {
  const InsetPanel({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      PanelTitle(title),
      Padding(
        padding: EdgeInsets.symmetric(horizontal: panelInset(context)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    ],
  );
}

Future<String?> askName(
  BuildContext context, {
  required String title,
  String initial = '',
}) => showField(
  context,
  FieldDialog(
    title: title,
    label: context.l10n.name,
    action: context.l10n.save,
    initial: initial,
    parse: (text) => text.trim().isEmpty ? null : text.trim(),
  ),
);

/// Shows [dialog], and returns what was entered.
Future<T?> showField<T extends Object>(
  BuildContext context,
  FieldDialog<T> dialog,
) => showDialog(context: outsidePlayer(context), builder: (_) => dialog);

/// A dialog that asks for one thing, and closes with it.
class FieldDialog<T extends Object> extends StatefulWidget {
  const FieldDialog({
    super.key,
    required this.title,
    required this.label,
    required this.action,
    required this.parse,
    this.initial = '',
    this.keyboardType,
    this.formatters,
  });

  final String title;
  final String label;

  /// What the button that takes the answer says.
  final String action;

  /// What the text stands for, or null while it is no answer.
  final T? Function(String text) parse;
  final String initial;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? formatters;

  @override
  State<FieldDialog<T>> createState() => _FieldDialogState<T>();
}

class _FieldDialogState<T extends Object> extends State<FieldDialog<T>> {
  late final _text = TextEditingController(text: widget.initial)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initial.length,
    );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _done() {
    final answer = widget.parse(_text.text);
    if (answer != null) Navigator.pop(context, answer);
  }

  @override
  Widget build(BuildContext context) => Accent(
    child: AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _text,
        autofocus: true,
        keyboardType: widget.keyboardType,
        inputFormatters: widget.formatters,
        decoration: InputDecoration(labelText: widget.label),
        onSubmitted: (_) => _done(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.l10n.cancel),
        ),
        FilledButton(onPressed: _done, child: Text(widget.action)),
      ],
    ),
  );
}
