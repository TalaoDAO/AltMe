import 'package:altme/chat_room/chat_room.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:material_ui/material_ui.dart';

class AltmeSupportChatPage extends StatelessWidget {
  const AltmeSupportChatPage({super.key, this.appBarTitle});

  final String? appBarTitle;

  static Route<void> route({String? appBarTitle}) {
    final route = MaterialPageRoute<void>(
      builder: (_) => AltmeSupportChatPage(appBarTitle: appBarTitle),
      settings: const RouteSettings(name: '/altmeSupportChatPage'),
    );
    return route;
  }

  @override
  Widget build(BuildContext context) {
    return ChatRoomView<AltmeChatSupportCubit>(appBarTitle: appBarTitle);
  }
}
