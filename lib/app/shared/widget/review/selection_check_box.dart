import 'package:material_ui/material_ui.dart';

/// The check box of a credential the user picks: a 24 px rounded square,
/// filled with the primary colour and showing a check mark when [checked].
///
/// It carries no semantics: the row it sits in says what is checked.
class SelectionCheckBox extends StatelessWidget {
  const SelectionCheckBox({required this.checked, super.key});

  final bool checked;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 200),
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          color: checked ? colorScheme.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: checked ? colorScheme.primary : colorScheme.outline,
            width: 1.5,
          ),
        ),
        child: checked
            ? Icon(Icons.check, size: 18, color: colorScheme.onPrimary)
            : null,
      ),
    );
  }
}
