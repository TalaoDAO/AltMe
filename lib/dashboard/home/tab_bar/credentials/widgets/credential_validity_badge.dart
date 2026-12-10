import 'package:altme/app/app.dart';
import 'package:altme/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

/// A green "valid" or red "invalid" dot, with its label beside it. Nothing is
/// shown while the status is not known (still checking, offline).
///
/// The [small] variant is the dot alone, for the corner of a card in a list.
/// The label stays available to screen readers.
class CredentialValidityBadge extends StatelessWidget {
  const CredentialValidityBadge({
    super.key,
    required this.credentialStatus,
    this.small = false,
  });

  final CredentialStatus? credentialStatus;

  /// Only the dot, on a thin outline so it stays visible on any card.
  final bool small;

  @override
  Widget build(BuildContext context) {
    final isValid = credentialStatus?.isValid;
    if (isValid == null) return const SizedBox.shrink();

    final l10n = context.l10n;
    final colorScheme = Theme.of(context).colorScheme;
    final label = isValid ? l10n.cardIsValid : l10n.cardIsInvalid;
    final color = isValid ? Colors.green : colorScheme.error;

    if (small) {
      return Semantics(
        label: label,
        child: Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: colorScheme.surface, width: 0.5),
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: colorScheme.onSurface),
          ),
        ),
      ],
    );
  }
}
