import 'package:altme/app/app.dart';
import 'package:altme/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

/// A green "valid" or red "invalid" dot with its label. Nothing is shown
/// while the status is not known (still checking, offline).
class CredentialValidityBadge extends StatelessWidget {
  const CredentialValidityBadge({
    super.key,
    required this.credentialStatus,
    this.small = false,
  });

  final CredentialStatus? credentialStatus;

  /// A smaller badge on a background, for the corner of a card in a list.
  final bool small;

  @override
  Widget build(BuildContext context) {
    final isValid = credentialStatus?.isValid;
    if (isValid == null) return const SizedBox.shrink();

    final l10n = context.l10n;
    final colorScheme = Theme.of(context).colorScheme;
    final label = isValid ? l10n.cardIsValid : l10n.cardIsInvalid;
    final textTheme = Theme.of(context).textTheme;

    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: small ? 8 : 10,
          height: small ? 8 : 10,
          decoration: BoxDecoration(
            color: isValid ? Colors.green : colorScheme.error,
            shape: BoxShape.circle,
          ),
        ),
        SizedBox(width: small ? 4 : 6),
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: (small ? textTheme.labelSmall : textTheme.bodyMedium)
                ?.copyWith(color: colorScheme.onSurface),
          ),
        ),
      ],
    );

    if (!small) return row;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: colorScheme.surface.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(12),
      ),
      child: row,
    );
  }
}
