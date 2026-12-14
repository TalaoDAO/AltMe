import 'package:altme/app/app.dart';
import 'package:material_ui/material_ui.dart';

/// A credential the user picks: its thumbnail, its name and a check box at
/// the end, with optional [details] (e.g. the data it holds) under the row.
/// The whole item is the tap target.
///
/// Several stack in one card, a hairline between them.
class CredentialSelectItem extends StatelessWidget {
  const CredentialSelectItem({
    required this.title,
    required this.thumbnail,
    required this.selected,
    required this.onChanged,
    super.key,
    this.details,
  });

  /// Name of the credential.
  final String title;

  /// The credential's card in small, usually a `CredentialThumbnail`.
  final Widget thumbnail;

  /// Whether the credential is picked.
  final bool selected;

  /// Called with the new value.
  final ValueChanged<bool> onChanged;

  /// Content under the row.
  final Widget? details;

  /// Width of the [thumbnail].
  static const double thumbnailWidth = 96;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      checked: selected,
      label: title,
      excludeSemantics: details == null,
      onTap: () => onChanged(!selected),
      child: InkWell(
        onTap: () => onChanged(!selected),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              Row(
                spacing: 16,
                children: [
                  SizedBox(
                    width: thumbnailWidth,
                    child: ExcludeSemantics(child: thumbnail),
                  ),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge!.copyWith(
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                  SelectionCheckBox(checked: selected),
                ],
              ),
              ?details,
            ],
          ),
        ),
      ),
    );
  }
}
