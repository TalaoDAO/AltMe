import 'package:altme/app/app.dart';
import 'package:material_ui/material_ui.dart';

/// A credential's card in small: [media] is laid out at the size of a full
/// card, [mediaDesignWidth] wide, then scaled down to fill the thumbnail,
/// with rounded corners and an optional [badge] over the top end corner.
class CredentialThumbnail extends StatelessWidget {
  const CredentialThumbnail({
    required this.media,
    required this.semanticLabel,
    super.key,
    this.aspectRatio = 143.5 / 80,
    this.mediaAspectRatio = Sizes.credentialAspectRatio,
    this.mediaDesignWidth = 327,
    this.badge,
  });

  /// The credential's card.
  final Widget media;

  /// What screen readers announce, the thumbnail having no text of its own.
  final String semanticLabel;

  /// Width over height of the thumbnail.
  final double aspectRatio;

  /// Width over height of the card [media] shows.
  final double mediaAspectRatio;

  /// Width [media] is laid out at before it is scaled.
  final double mediaDesignWidth;

  /// Small widget over the top end corner, for example a count.
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: FittedBox(
                fit: BoxFit.cover,
                clipBehavior: Clip.hardEdge,
                child: SizedBox(
                  width: mediaDesignWidth,
                  height: mediaDesignWidth / mediaAspectRatio,
                  child: media,
                ),
              ),
            ),
            if (badge != null)
              PositionedDirectional(top: 2, end: 2, child: badge!),
          ],
        ),
      ),
    );
  }
}
