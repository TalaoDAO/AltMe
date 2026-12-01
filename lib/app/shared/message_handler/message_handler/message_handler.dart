import 'package:material_ui/material_ui.dart';

mixin MessageHandler implements Exception {
  String getMessage(
    BuildContext context,
    MessageHandler messageHandler, {
    String? injectedMessage,
  }) {
    return 'Unknown message';
  }
}
