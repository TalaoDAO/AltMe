import 'package:material_ui/material_ui.dart';

/// The heading of a group on a review screen, e.g. "Data to be shared".
class ReviewSectionTitle extends StatelessWidget {
  const ReviewSectionTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      child: Text(
        title,
        style: theme.textTheme.titleMedium!.copyWith(
          fontWeight: FontWeight.w700,
          color: theme.colorScheme.onSurface,
        ),
      ),
    );
  }
}
