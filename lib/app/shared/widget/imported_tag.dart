import 'package:altme/app/app.dart';
import 'package:altme/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

class ImportedTag extends StatelessWidget {
  const ImportedTag({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsets.all(Sizes.spaceXSmall),
      decoration: BoxDecoration(
        color: Theme.of(context).highlightColor,
        border: Border.all(
          color: Theme.of(
            context,
          ).colorScheme.onSurface.withValues(alpha: 0.12),
          width: 0.35,
        ),
        borderRadius: const BorderRadius.all(
          Radius.circular(Sizes.smallRadius),
        ),
      ),
      child: Text(
        l10n.imported.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall,
      ),
    );
  }
}
