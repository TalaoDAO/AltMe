import 'package:altme/app/app.dart';
import 'package:material_ui/material_ui.dart';

/// An issuer's or verifier's logo, fitted inside a circle with a thin
/// border, as the credential acceptance and presentation screens draw it.
class EntityLogo extends StatelessWidget {
  const EntityLogo({required this.logoUri, this.size = 44, super.key});

  final String logoUri;

  /// Outer diameter, border included.
  final double size;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final padding = size * 0.14;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(padding),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: colorScheme.reviewCard,
          border: Border.all(color: colorScheme.outlineVariant),
        ),
        child: ClipOval(
          child: CachedImageFromNetwork(
            logoUri,
            fit: BoxFit.contain,
            height: size - 2 * padding - 2,
            width: size - 2 * padding - 2,
            showLoading: false,
            errorMessage: '',
          ),
        ),
      ),
    );
  }
}
