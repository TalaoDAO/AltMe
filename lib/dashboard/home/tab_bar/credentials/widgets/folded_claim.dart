import 'package:altme/app/app.dart';
import 'package:material_ui/material_ui.dart';

/// The label of one shared claim, with its value one tap away, as the
/// presentation screens list what a verifier or reader asks for. [note], when
/// given, reads under the label, e.g. that the reader keeps the value.
class FoldedClaim extends StatelessWidget {
  const FoldedClaim({
    super.key,
    required this.title,
    required this.value,
    this.note,
  });

  final String title;
  final String value;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final note = this.note;
    return ExpansionTile(
      shape: const Border(),
      collapsedShape: const Border(),
      tilePadding: EdgeInsets.zero,
      dense: true,
      // Rows as tall as their label, not a Material tile's 48 dp minimum.
      minTileHeight: 0,
      visualDensity: VisualDensity.compact,
      title: Text(title, style: textTheme.titleSmall),
      subtitle: note == null ? null : Text(note, style: textTheme.bodySmall),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      expandedAlignment: Alignment.centerLeft,
      // CredentialField shows a data: URI image as a picture.
      children: [
        CredentialField(
          value: value,
          showVertically: true,
          padding: EdgeInsets.zero,
        ),
      ],
    );
  }
}

/// The mark of a credential the user picks among several answering the same
/// request: the check box of the credential acceptance screen. Screen readers
/// hear one choice of a group when [exclusive], a check box of its own when
/// the request takes several.
class CredentialSelectionMark extends StatelessWidget {
  const CredentialSelectionMark({
    super.key,
    required this.selected,
    this.exclusive = true,
  });

  final bool selected;

  /// Whether picking this credential leaves out the others.
  final bool exclusive;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: exclusive ? selected : null,
      checked: exclusive ? null : selected,
      inMutuallyExclusiveGroup: exclusive,
      child: SelectionCheckBox(checked: selected),
    );
  }
}
