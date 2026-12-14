import 'package:altme/app/shared/message_handler/message_handler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/helpers.dart';

class TestMessageHandler with MessageHandler {}

void main() {
  group('MessageHandler Test', () {
    testWidgets('returns Unknown message', (tester) async {
      final TestMessageHandler messageHandler = TestMessageHandler();
      await tester.pumpApp(Container());
      final BuildContext context = tester.element(find.byType(Container));
      final String text = messageHandler.getMessage(context, messageHandler);
      expect(text, 'Unknown message');
    });
  });
}
