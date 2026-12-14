import 'package:material_ui/material_ui.dart';

class NotifyDot extends StatelessWidget {
  const NotifyDot({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 10,
      width: 10,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.red,
      ),
    );
  }
}
