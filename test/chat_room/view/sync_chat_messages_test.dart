import 'package:altme/chat_room/chat_room.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const first = TextMessage(id: '1', authorId: 'me', text: 'first');
  const second = TextMessage(id: '2', authorId: 'me', text: 'second');

  late InMemoryChatController controller;

  setUp(() {
    controller = InMemoryChatController();
  });

  tearDown(() {
    controller.dispose();
  });

  group('syncChatMessages', () {
    test('stores the newest-first list oldest first', () async {
      await syncChatMessages(controller, [second, first]);

      expect(controller.messages, [first, second]);
    });

    test('sets the list when a message is added', () async {
      await syncChatMessages(controller, [first]);
      final operations = <ChatOperationType>[];
      final subscription = controller.operationsStream.listen(
        (operation) => operations.add(operation.type),
      );

      await syncChatMessages(controller, [second, first]);
      await Future<void>.delayed(Duration.zero);

      expect(controller.messages, [first, second]);
      expect(operations, [ChatOperationType.set]);
      await subscription.cancel();
    });

    test('updates a changed message in place', () async {
      await syncChatMessages(controller, [second, first]);
      final operations = <ChatOperationType>[];
      final subscription = controller.operationsStream.listen(
        (operation) => operations.add(operation.type),
      );
      final seen = second.copyWith(status: MessageStatus.seen);

      await syncChatMessages(controller, [seen, first]);
      await Future<void>.delayed(Duration.zero);

      expect(controller.messages, [first, seen]);
      expect(operations, [ChatOperationType.update]);
      await subscription.cancel();
    });

    test('emits nothing when the list is unchanged', () async {
      await syncChatMessages(controller, [second, first]);
      final operations = <ChatOperationType>[];
      final subscription = controller.operationsStream.listen(
        (operation) => operations.add(operation.type),
      );

      await syncChatMessages(controller, [second, first]);
      await Future<void>.delayed(Duration.zero);

      expect(operations, isEmpty);
      await subscription.cancel();
    });
  });
}
