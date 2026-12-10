import 'package:altme/app/shared/widget/review/review_colors.dart';
import 'package:material_ui/material_ui.dart';

/// Below it, every `CredentialField` is drawn as a row of the data card of
/// the review screens: its label at the start in a regular weight, its value
/// at the end in bold, a hairline under the row.
class ClaimRowsScope extends InheritedWidget {
  const ClaimRowsScope({required super.child, super.key});

  /// Whether [context] is below a [ClaimRowsScope].
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ClaimRowsScope>() != null;

  @override
  bool updateShouldNotify(ClaimRowsScope oldWidget) => false;
}

/// A card whose `CredentialField`s are rows (see [ClaimRowsScope]), as the
/// review screens list a credential's data.
class ClaimRowsCard extends StatelessWidget {
  const ClaimRowsCard({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.reviewCard,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: ClaimRowsScope(child: child),
      ),
    );
  }
}
