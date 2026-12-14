import 'package:flutter_chat_core/flutter_chat_core.dart';
import 'package:matrix/matrix.dart' hide User;
import 'package:uuid/uuid.dart';

/// Maps a matrix `m.room.message` [event] to a chat [Message].
///
/// The matrix event id and the event itself go into `metadata`, read back
/// through [MatrixMessage].
Message mapEventToMessage(Event event) {
  final metadata = <String, dynamic>{
    MatrixMessage.eventIdKey: event.eventId,
    MatrixMessage.eventKey: event,
  };
  final createdAt = event.originServerTs;
  final status = mapEventStatusToMessageStatus(event.status);
  final info = event.content['info'];
  final size = info is Map ? (info['size'] as num?)?.toInt() : null;

  switch (event.messageType) {
    case MessageTypes.Image:
      return ImageMessage(
        id: const Uuid().v4(),
        authorId: event.senderId,
        createdAt: createdAt,
        status: status,
        metadata: metadata,
        source: _mxcUrl(event),
        size: size,
      );
    case MessageTypes.File:
      return FileMessage(
        id: const Uuid().v4(),
        authorId: event.senderId,
        createdAt: createdAt,
        status: status,
        metadata: metadata,
        source: _mxcUrl(event),
        name: event.plaintextBody,
        size: size,
      );
    case MessageTypes.Audio:
      final duration = info is Map ? info['duration'] as int? : null;
      return AudioMessage(
        id: const Uuid().v4(),
        authorId: event.senderId,
        createdAt: createdAt,
        status: status,
        metadata: metadata,
        source: _mxcUrl(event),
        duration: Duration(milliseconds: duration ?? 0),
        size: size,
      );
    case MessageTypes.Text:
      final isDeleted = event.unsigned?['redacted_because'] != null;
      return TextMessage(
        id: event.unsigned?['transaction_id'] as String? ?? const Uuid().v4(),
        authorId: event.senderId,
        createdAt: createdAt,
        status: status,
        metadata: metadata,
        text: isDeleted ? 'Message deleted' : event.plaintextBody,
      );
    default:
      return TextMessage(
        id: const Uuid().v4(),
        authorId: event.senderId,
        createdAt: createdAt,
        status: status,
        metadata: metadata,
        text: event.plaintextBody,
      );
  }
}

MessageStatus mapEventStatusToMessageStatus(EventStatus status) =>
    switch (status) {
      EventStatus.error => MessageStatus.error,
      EventStatus.sending => MessageStatus.sending,
      EventStatus.sent => MessageStatus.sent,
      EventStatus.synced => MessageStatus.seen,
    };

/// The mxc url of a media event: `url` in clear rooms, `file.url` in
/// encrypted ones.
String _mxcUrl(Event event) {
  final file = event.content['file'];
  final url = file is Map ? file['url'] : event.content['url'];
  return url as String? ?? '';
}

/// Matrix data carried in a chat [Message]'s metadata.
extension MatrixMessage on Message {
  static const eventIdKey = 'eventId';
  static const eventKey = 'event';
  static const isLoadingKey = 'isLoading';

  /// The matrix event id, null for a message not yet echoed by the server.
  String? get eventId => metadata?[eventIdKey] as String?;

  /// The matrix event, null for a message not yet echoed by the server.
  Event? get event => metadata?[eventKey] as Event?;

  /// Whether a file message is being downloaded.
  bool get isLoading => metadata?[isLoadingKey] == true;
}
