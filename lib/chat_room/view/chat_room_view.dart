import 'dart:io';
import 'dart:math';

import 'package:altme/app/app.dart';
import 'package:altme/chat_room/chat_room.dart';
import 'package:altme/chat_room/widget/mxc_image.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/l10n/l10n.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart';
import 'package:flutter_chat_ui/flutter_chat_ui.dart';
import 'package:flutter_link_previewer/flutter_link_previewer.dart';
import 'package:flyer_chat_file_message/flyer_chat_file_message.dart';
import 'package:material_ui/material_ui.dart';
import 'package:visibility_detector/visibility_detector.dart';

class ChatRoomView<B extends ChatRoomCubit> extends StatefulWidget {
  const ChatRoomView({super.key, this.appBarTitle, this.chatWelcomeMessage});

  final String? appBarTitle;
  final String? chatWelcomeMessage;

  @override
  _ChatRoomViewState<B> createState() => _ChatRoomViewState();
}

class _ChatRoomViewState<B extends ChatRoomCubit> extends State<ChatRoomView> {
  B? liveChatCubit;

  bool pageIsVisible = false;

  late final InMemoryChatController _chatController;

  @override
  void initState() {
    super.initState();
    _chatController = InMemoryChatController(
      messages: context.read<B>().state.messages.reversed.toList(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      liveChatCubit = context.read<B>();

      await context.read<AltmeChatSupportCubit>().init();

      /// we are on same screen, it is considered as read
      context.read<AltmeChatSupportCubit>().hardCodeAllMessageAsRead();
    });
  }

  @override
  void dispose() {
    _chatController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;

    final adaptiveOnPrimary = colorScheme.primaryContainer.adaptiveTopColor;
    final adaptiveOnSurface = colorScheme.surface.adaptiveTopColor;

    return BasePage(
      title: widget.appBarTitle,
      scrollView: false,
      titleLeading: widget.appBarTitle == null
          ? null
          : const BackLeadingButton(),
      titleAlignment: Alignment.topCenter,
      padding: const EdgeInsets.all(Sizes.spaceSmall),
      body: BlocConsumer<B, ChatRoomState>(
        listenWhen: (previous, current) =>
            previous.messages != current.messages,
        listener: (context, state) =>
            syncChatMessages(_chatController, state.messages),
        builder: (context, ChatRoomState state) {
          if (state.status == AppStatus.loading) {
            return const Center(child: CircularProgressIndicator());
          } else if (state.status == AppStatus.error) {
            String message = '';
            if (state.message != null) {
              if (state.message!.stringMessage != null) {
                message = state.message!.stringMessage!;
              } else if (state.message!.messageHandler != null) {
                final MessageHandler messageHandler =
                    state.message!.messageHandler!;
                message = messageHandler.getMessage(context, messageHandler);
              }
            }
            return Center(
              child: ErrorView(message: message, onTap: liveChatCubit!.init),
            );
          } else {
            if (liveChatCubit == null) {
              return Container();
            }
            if (pageIsVisible) {
              liveChatCubit!.setMessagesAsRead();
            }
            return VisibilityDetector(
              key: const Key('chat-widget'),
              onVisibilityChanged: (visibilityInfo) {
                if (visibilityInfo.visibleFraction == 1.0) {
                  liveChatCubit!.setMessagesAsRead();
                  pageIsVisible = true;
                } else {
                  FocusManager.instance.primaryFocus?.unfocus();
                  pageIsVisible = false;
                }
              },
              child: Stack(
                alignment: Alignment.topCenter,
                children: [
                  Chat(
                    currentUserId: state.user?.id ?? '',
                    resolveUser: (id) async => User(id: id),
                    chatController: _chatController,
                    theme: ChatTheme.fromThemeData(theme).copyWith(
                      colors: ChatColors(
                        primary: colorScheme.primaryContainer,
                        onPrimary: adaptiveOnPrimary,
                        surface: colorScheme.surface,
                        onSurface: adaptiveOnSurface,
                        surfaceContainerLow: colorScheme.secondaryContainer,
                        surfaceContainer: colorScheme.secondaryContainer,
                        surfaceContainerHigh: colorScheme.secondaryContainer,
                      ),
                      typography: ChatTypography.fromThemeData(theme).copyWith(
                        bodyMedium: textTheme.bodyMedium!.copyWith(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          height: 1.5,
                        ),
                        labelSmall: textTheme.labelSmall!.copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          height: 1.333,
                        ),
                      ),
                      shape: const BorderRadius.all(Radius.circular(20)),
                    ),
                    builders: Builders(
                      imageMessageBuilder:
                          (
                            context,
                            message,
                            index, {
                            required isSentByMe,
                            groupStatus,
                          }) => _buildImageMessage(message),
                      fileMessageBuilder:
                          (
                            context,
                            message,
                            index, {
                            required isSentByMe,
                            groupStatus,
                          }) => FlyerChatFileMessage(
                            message: message,
                            index: index,
                            topWidget: message.isLoading
                                ? const LinearProgressIndicator()
                                : null,
                          ),
                      linkPreviewBuilder: (context, message, isSentByMe) =>
                          LinkPreview(
                            text: message.text,
                            linkPreviewData: message.linkPreviewData,
                            onLinkPreviewDataFetched: (data) => liveChatCubit!
                                .handleLinkPreviewDataFetched(message, data),
                          ),
                    ),
                    onMessageSend: (text) {
                      FocusManager.instance.primaryFocus?.unfocus();
                      liveChatCubit!.onSendPressed(text);
                    },
                    onAttachmentTap: _handleAttachmentPressed,
                    onMessageTap:
                        (_, message, {required index, required details}) =>
                            liveChatCubit!.handleMessageTap(message),
                  ),
                  if (state.messages.isEmpty)
                    BackgroundCard(
                      padding: const EdgeInsets.all(Sizes.spaceSmall),
                      margin: const EdgeInsets.all(Sizes.spaceNormal),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.chatWelcomeMessage ??
                                l10n.supportChatWelcomeMessage,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          const SizedBox(height: Sizes.spaceSmall),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.lock, size: Sizes.icon),
                              const SizedBox(width: Sizes.space2XSmall),
                              Flexible(
                                child: MyText(
                                  l10n.e2eEncyptedChat,
                                  maxLines: 1,
                                  minFontSize: 8,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium!
                                      .copyWith(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.tertiary,
                                      ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            );
          }
        },
      ),
    );
  }

  void _handleAttachmentPressed() {
    showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext context) => SafeArea(
        child: SizedBox(
          height: 144,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  liveChatCubit!.handleImageSelection();
                },
                child: const Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text('Photo'),
                ),
              ),
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  liveChatCubit!.handleFileSelection();
                },
                child: const Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text('File'),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text('Cancel'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImageMessage(ImageMessage message) {
    final link = message.source;
    if (link.isEmpty) return Container();

    final image = link.startsWith('mxc')
        ? MxcImage(url: link, event: message.event, fit: BoxFit.contain)
        : TransparentInkWell(
            onTap: () {
              Navigator.of(context).push<void>(
                PhotoViewer.route(imageProvider: FileImage(File(link))),
              );
            },
            child: Image.file(File(link), fit: BoxFit.contain),
          );
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: min(MediaQuery.sizeOf(context).width * 0.72, 440),
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.all(Radius.circular(20)),
        child: image,
      ),
    );
  }
}

/// Mirrors the cubit's newest-first [newestFirst] list into [controller],
/// which keeps messages oldest first. A list with the same ids in the same
/// order is updated in place, so a status change doesn't re-animate the
/// message.
Future<void> syncChatMessages(
  ChatController controller,
  List<Message> newestFirst,
) async {
  final messages = newestFirst.reversed.toList();
  final current = controller.messages;
  final sameIds =
      current.length == messages.length &&
      List.generate(
        messages.length,
        (i) => current[i].id == messages[i].id,
      ).every((same) => same);
  if (!sameIds) return controller.setMessages(messages);

  for (var i = 0; i < messages.length; i++) {
    if (current[i] != messages[i]) {
      await controller.updateMessage(current[i], messages[i]);
    }
  }
}
