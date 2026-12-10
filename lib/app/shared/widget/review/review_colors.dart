import 'package:material_ui/material_ui.dart';

/// The colours of the screens where the user reviews credentials before they
/// are added or shared (issuance acceptance, presentation request, proximity
/// request and reader result), taken from the app's [ColorScheme]: cards of
/// [reviewCard] on a page of [reviewBackground], the way the design draws
/// white cards on a light grey page.
extension ReviewColors on ColorScheme {
  /// Behind the cards, title bar included.
  Color get reviewBackground => surfaceContainerLow;

  /// A card, and the hairline between the rows of a card is
  /// [reviewBackground].
  Color get reviewCard => surfaceContainerLowest;
}
