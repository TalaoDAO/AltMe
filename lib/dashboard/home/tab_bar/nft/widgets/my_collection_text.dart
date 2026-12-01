import 'package:altme/l10n/l10n.dart';

import 'package:material_ui/material_ui.dart';

class MyCollectionText extends StatelessWidget {
  const MyCollectionText({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        l10n.myCollection,
        style: Theme.of(context).textTheme.titleLarge,
      ),
    );
  }
}
