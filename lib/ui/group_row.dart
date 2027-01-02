import 'package:material_ui/material_ui.dart';

import 'list_row.dart';
import 'tokens.dart';

/// A list item for what holds songs.
class GroupRow extends StatelessWidget {
  const GroupRow({
    super.key,
    required this.leading,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.locale,
    this.trailing = const [],
  });

  final Widget leading;
  final String title;
  final String? subtitle;
  final Locale? locale;
  final VoidCallback onTap;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) => ListRow(
    leading: leading,
    onTap: onTap,
    trailing: trailing,
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          locale: locale,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.text.bodyLarge,
        ),
        if (subtitle case final subtitle? when subtitle.isNotEmpty)
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.bodyMedium!.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    ),
  );
}
