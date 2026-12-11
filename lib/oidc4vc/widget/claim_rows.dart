import 'package:altme/app/app.dart';
import 'package:altme/app/shared/helper_functions/value_type_if_null.dart';
import 'package:altme/chat_room/chat_room.dart';
import 'package:altme/oidc4vc/widget/claim_list.dart';
import 'package:material_ui/material_ui.dart';

/// The data of a credential, as the screens that add or share it list it: a
/// card with one row per claim, its label at the start in a regular weight
/// and its value at the end in bold, a hairline between the rows.
class ClaimRows extends StatelessWidget {
  const ClaimRows({required this.claims, this.title, super.key});

  final List<ClaimEntry> claims;

  /// Heading above the card.
  final String? title;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: 16,
      children: [
        if (title != null) ReviewSectionTitle(title!),
        DecoratedBox(
          decoration: BoxDecoration(
            color: colorScheme.reviewCard,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < claims.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      thickness: 1,
                      color: colorScheme.reviewBackground,
                    ),
                  _ClaimRow(claim: claims[i]),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ClaimRow extends StatelessWidget {
  const _ClaimRow({required this.claim});

  final ClaimEntry claim;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final note = claim.note;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 16,
          children: [
            Expanded(
              child: Padding(
                // A nested claim is indented under its parent.
                padding: EdgeInsetsDirectional.only(start: 16.0 * claim.depth),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      claim.label,
                      style: theme.textTheme.bodyMedium!.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (note != null)
                      Text(
                        note,
                        style: theme.textTheme.bodySmall!.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            // Half the row each, the value against the end.
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: _Value(value: claim.value),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Value extends StatelessWidget {
  const _Value({required this.value});

  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // A data: URI image (e.g. a portrait) is shown as a picture, full screen
    // on a tap.
    if (valueTypeIfNull(value) != null) {
      final bytes = decodeImageData(value);
      if (bytes == null) return const SizedBox.shrink();
      final image = MemoryImage(bytes);
      return Semantics(
        image: true,
        button: true,
        child: GestureDetector(
          key: const Key('claim_image'),
          onTap: () => Navigator.of(
            context,
          ).push<void>(PhotoViewer.route(imageProvider: image)),
          // A fixed box: the tap target does not wait for the picture.
          child: SizedBox.square(
            dimension: 96,
            child: Image(
              image: image,
              fit: BoxFit.contain,
              alignment: AlignmentDirectional.centerEnd,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
        ),
      );
    }
    return Text(
      value,
      textAlign: TextAlign.end,
      style: theme.textTheme.bodyMedium!.copyWith(
        fontWeight: FontWeight.w700,
        color: theme.colorScheme.onSurface,
      ),
    );
  }
}
