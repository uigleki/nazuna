import 'package:material_ui/material_ui.dart';

import 'accent.dart';
import 'l10n.dart';
import 'tokens.dart';

/// An [EmptyState] in what the slivers above leave free.
class EmptySliver extends StatelessWidget {
  const EmptySliver({
    super.key,
    required this.icon,
    required this.title,
    required this.text,
  });

  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => SliverFillRemaining(
    hasScrollBody: false,
    child: EmptyState(icon: icon, title: title, text: text),
  );
}

/// Says that a search for [query] found nothing.
class NoMatches extends StatelessWidget {
  const NoMatches(this.query, {super.key});

  final String query;

  @override
  Widget build(BuildContext context) => EmptySliver(
    icon: Icons.search_off_rounded,
    title: context.l10n.noMatches,
    text: context.l10n.noMatchesText(query),
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.text,
    this.action,
  });

  final IconData icon;
  final String title;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Space.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Accent.builder(
              builder: (context) => Icon(
                icon,
                size: Space.xxxl,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(height: Space.l),
            Text(title, style: theme.textTheme.titleLarge),
            const SizedBox(height: Space.s),
            Text(
              text,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium!.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (action != null) ...[
              const SizedBox(height: Space.xl),
              Accent(child: action!),
            ],
          ],
        ),
      ),
    );
  }
}
