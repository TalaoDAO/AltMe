import 'package:altme/app/app.dart';
import 'package:material_ui/material_ui.dart';

class BottomBarDecoration extends StatelessWidget {
  const BottomBarDecoration({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: BackgroundCard(
        padding: const EdgeInsets.all(8),
        borderRadius: 0,
        height: 65,
        child: child,
      ),
    );
  }
}
