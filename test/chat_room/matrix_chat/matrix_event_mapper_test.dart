import 'package:altme/chat_room/chat_room.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart' hide User;
import 'package:mocktail/mocktail.dart';

class MockClient extends Mock implements Client {}

void main() {
  late Room room;
  final originServerTs = DateTime.utc(2026, 12, 1, 10, 30);

  setUp(() {
    room = Room(id: '!room:talao.co', client: MockClient());
  });

  Event buildEvent(
    Map<String, dynamic> content, {
    Map<String, dynamic>? unsigned,
  }) => Event(
    content: content,
    type: EventTypes.Message,
    eventId: r'$event',
    senderId: '@support:talao.co',
    originServerTs: originServerTs,
    unsigned: unsigned,
    room: room,
  );

  group('mapEventToMessage', () {
    test('maps a text event, keeping its transaction id as message id', () {
      final event = buildEvent(
        {'msgtype': MessageTypes.Text, 'body': 'Hello'},
        unsigned: {'transaction_id': 'tx-1'},
      );

      final message = mapEventToMessage(event);

      expect(message, isA<TextMessage>());
      message as TextMessage;
      expect(message.id, 'tx-1');
      expect(message.text, 'Hello');
      expect(message.authorId, '@support:talao.co');
      expect(message.createdAt, originServerTs);
      expect(message.status, MessageStatus.seen);
      expect(message.eventId, r'$event');
      expect(message.event, same(event));
    });

    test('maps a redacted text event to "Message deleted"', () {
      final event = buildEvent(
        {'msgtype': MessageTypes.Text, 'body': 'Hello'},
        unsigned: {
          'redacted_because': {'type': 'm.room.redaction'},
        },
      );

      final message = mapEventToMessage(event) as TextMessage;

      expect(message.text, 'Message deleted');
      expect(message.id, isNotEmpty);
    });

    test('maps an encrypted image event to its file url and size', () {
      final event = buildEvent({
        'msgtype': MessageTypes.Image,
        'body': 'photo.jpg',
        'file': {'url': 'mxc://talao.co/encrypted'},
        'info': {'size': 2048},
      });

      final message = mapEventToMessage(event);

      expect(message, isA<ImageMessage>());
      message as ImageMessage;
      expect(message.source, 'mxc://talao.co/encrypted');
      expect(message.size, 2048);
      expect(message.event, same(event));
    });

    test('maps an unencrypted image event to its url', () {
      final event = buildEvent({
        'msgtype': MessageTypes.Image,
        'body': 'photo.jpg',
        'url': 'mxc://talao.co/clear',
      });

      final message = mapEventToMessage(event) as ImageMessage;

      expect(message.source, 'mxc://talao.co/clear');
      expect(message.size, isNull);
    });

    test('maps a file event to its name, mxc url and size', () {
      final event = buildEvent({
        'msgtype': MessageTypes.File,
        'body': 'report.pdf',
        'file': {'url': 'mxc://talao.co/report'},
        'info': {'size': 4096},
      });

      final message = mapEventToMessage(event);

      expect(message, isA<FileMessage>());
      message as FileMessage;
      expect(message.name, 'report.pdf');
      expect(message.source, 'mxc://talao.co/report');
      expect(message.size, 4096);
      expect(message.eventId, r'$event');
    });

    test('maps a file event without url to an empty source', () {
      final event = buildEvent({
        'msgtype': MessageTypes.File,
        'body': 'report.pdf',
      });

      final message = mapEventToMessage(event) as FileMessage;

      expect(message.source, isEmpty);
    });

    test('maps an audio event to its duration and size', () {
      final event = buildEvent({
        'msgtype': MessageTypes.Audio,
        'body': 'voice.ogg',
        'url': 'mxc://talao.co/voice',
        'info': {'duration': 3500, 'size': 512},
      });

      final message = mapEventToMessage(event);

      expect(message, isA<AudioMessage>());
      message as AudioMessage;
      expect(message.duration, const Duration(milliseconds: 3500));
      expect(message.size, 512);
      expect(message.source, 'mxc://talao.co/voice');
    });

    test('maps an audio event without info to a zero duration', () {
      final event = buildEvent({
        'msgtype': MessageTypes.Audio,
        'body': 'voice.ogg',
        'url': 'mxc://talao.co/voice',
      });

      final message = mapEventToMessage(event) as AudioMessage;

      expect(message.duration, Duration.zero);
      expect(message.size, isNull);
    });

    test('maps any other message type to a text message with its body', () {
      final event = buildEvent({
        'msgtype': MessageTypes.Notice,
        'body': 'Server notice',
      });

      final message = mapEventToMessage(event);

      expect(message, isA<TextMessage>());
      expect((message as TextMessage).text, 'Server notice');
    });
  });

  group('mapEventStatusToMessageStatus', () {
    test('maps every event status', () {
      expect(
        mapEventStatusToMessageStatus(EventStatus.error),
        MessageStatus.error,
      );
      expect(
        mapEventStatusToMessageStatus(EventStatus.sending),
        MessageStatus.sending,
      );
      expect(
        mapEventStatusToMessageStatus(EventStatus.sent),
        MessageStatus.sent,
      );
      expect(
        mapEventStatusToMessageStatus(EventStatus.synced),
        MessageStatus.seen,
      );
    });
  });

  group('MatrixMessage', () {
    test('is empty for a message not echoed by the server yet', () {
      const message = TextMessage(id: 'local', authorId: 'me', text: 'Hi');

      expect(message.eventId, isNull);
      expect(message.event, isNull);
      expect(message.isLoading, isFalse);
    });

    test('reads the loading flag from metadata', () {
      const message = FileMessage(
        id: 'file',
        authorId: 'me',
        source: '/tmp/report.pdf',
        name: 'report.pdf',
        metadata: {MatrixMessage.isLoadingKey: true},
      );

      expect(message.isLoading, isTrue);
    });
  });
}
