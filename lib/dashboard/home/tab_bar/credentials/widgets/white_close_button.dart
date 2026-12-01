import 'package:altme/app/app.dart';
import 'package:material_ui/material_ui.dart';

class WhiteCloseButton extends StatelessWidget {
  const WhiteCloseButton({super.key});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: () => Navigator.of(context).pop(),
      icon: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Theme.of(context).colorScheme.onSurface,
        ),
        child: Icon(
          Icons.close,
          color: Theme.of(context).colorScheme.surface,
          size: Sizes.icon,
        ),
      ),
    );
  }
}
