import 'package:material_ui/material_ui.dart';

import 'home.dart';
import 'l10n.dart';
import 'tokens.dart';

/// Material 3's search bar, filtering the section shown.
class SearchField extends StatelessWidget {
  const SearchField({super.key, required this.home, this.actions = const []});

  final HomeController home;

  /// What follows the field inside the bar.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([home.query, home.section]),
    builder: (context, _) => SearchBar(
      controller: home.text,
      focusNode: home.focus,
      textInputAction: TextInputAction.search,
      onChanged: (text) => home.query.value = text,
      hintText: home.section.value.searchHint(context.l10n),
      elevation: const WidgetStatePropertyAll(0),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: Space.l),
      ),
      leading: const Icon(Icons.search_rounded),
      trailing: [
        if (home.query.value.isNotEmpty)
          IconButton(
            tooltip: context.l10n.clear,
            onPressed: home.clear,
            icon: const Icon(Icons.close_rounded),
          ),
        ...actions,
      ],
    ),
  );
}
