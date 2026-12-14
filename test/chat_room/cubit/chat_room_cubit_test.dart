import 'package:altme/app/app.dart';
import 'package:altme/chat_room/chat_room.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:secure_storage/secure_storage.dart';

class MockMatrixChatImpl extends Mock implements MatrixChatImpl {}

class MockProfileCubit extends MockCubit<ProfileState>
    implements ProfileCubit {}

class MockSecureStorageProvider extends Mock implements SecureStorageProvider {}

void main() {
  late MatrixChatImpl matrixChat;

  const textMessage = TextMessage(
    id: 'text',
    authorId: '@support:talao.co',
    text: 'See https://talao.co',
  );
  const otherMessage = TextMessage(
    id: 'other',
    authorId: '@me:talao.co',
    text: 'Thanks',
  );

  setUp(() {
    matrixChat = MockMatrixChatImpl();
  });

  AltmeChatSupportCubit buildCubit() => AltmeChatSupportCubit(
    secureStorageProvider: MockSecureStorageProvider(),
    matrixChat: matrixChat,
    profileCubit: MockProfileCubit(),
    roomIdStoredKey: SecureStorageKeys.chatSupportRoomId,
  );

  group('ChatRoomCubit', () {
    test('onSendPressed sends the text through the matrix chat', () async {
      when(
        () => matrixChat.onSendPressed(
          text: any(named: 'text'),
          onMessageCreated: any(named: 'onMessageCreated'),
        ),
      ).thenAnswer((_) async {});

      await buildCubit().onSendPressed('Hello');

      verify(
        () => matrixChat.onSendPressed(
          text: 'Hello',
          onMessageCreated: any(named: 'onMessageCreated'),
        ),
      ).called(1);
    });

    blocTest<AltmeChatSupportCubit, ChatRoomState>(
      'handleLinkPreviewDataFetched stores the preview on its message only',
      build: buildCubit,
      seed: () => const ChatRoomState(messages: [textMessage, otherMessage]),
      act: (cubit) => cubit.handleLinkPreviewDataFetched(
        textMessage,
        const LinkPreviewData(link: 'https://talao.co', title: 'Talao'),
      ),
      expect: () => [
        const ChatRoomState(
          messages: [
            TextMessage(
              id: 'text',
              authorId: '@support:talao.co',
              text: 'See https://talao.co',
              linkPreviewData: LinkPreviewData(
                link: 'https://talao.co',
                title: 'Talao',
              ),
            ),
            otherMessage,
          ],
        ),
      ],
    );

    blocTest<AltmeChatSupportCubit, ChatRoomState>(
      'handleLinkPreviewDataFetched ignores a message no longer in the list',
      build: buildCubit,
      seed: () => const ChatRoomState(messages: [otherMessage]),
      act: (cubit) => cubit.handleLinkPreviewDataFetched(
        textMessage,
        const LinkPreviewData(link: 'https://talao.co'),
      ),
      expect: () => const <ChatRoomState>[],
    );

    blocTest<AltmeChatSupportCubit, ChatRoomState>(
      'handleMessageTap ignores a message that is not a file',
      build: buildCubit,
      seed: () => const ChatRoomState(messages: [textMessage]),
      act: (cubit) => cubit.handleMessageTap(textMessage),
      expect: () => const <ChatRoomState>[],
    );
  });
}
