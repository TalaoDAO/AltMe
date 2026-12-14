import 'package:altme/app/shared/widget/review/review_colors.dart';
import 'package:material_ui/material_ui.dart';

/// A card naming an issuer or a verifier: an optional logo at the start, a
/// small [label] (e.g. "Issued by") over the [name], and an optional mark at
/// the end, such as whether the entity is trusted.
class EntityCard extends StatelessWidget {
  const EntityCard({
    required this.name,
    super.key,
    this.label,
    this.leading,
    this.trailing,
  });

  /// Name of the entity.
  final String name;

  /// Small text above the [name].
  final String? label;

  /// Logo at the start of the row.
  final Widget? leading;

  /// Mark at the end of the row.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.reviewCard,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          spacing: 16,
          children: [
            ?leading,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (label != null)
                    Text(
                      label!,
                      style: textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.w400,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  Text(
                    name,
                    style: textTheme.bodyLarge!.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}
