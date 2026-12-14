import 'package:altme/app/app.dart';
import 'package:altme/chat_room/chat_room.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:secure_storage/secure_storage.dart';

class HomeCredentialItem extends StatelessWidget {
  const HomeCredentialItem({super.key, required this.credentialModel});

  final CredentialModel credentialModel;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        _item(context),
        // The bottom right corner is shared with the batch count, so the dot
        // sits beside it for a batch.
        Positioned(
          right: credentialModel.batchId == null ? 8 : 40,
          bottom: 8,
          child: _ValidityBadge(credentialModel: credentialModel),
        ),
      ],
    );
  }

  Widget _item(BuildContext context) {
    if (credentialModel.data['credentialSubject']?['chatSupport'] != null) {
      final cardChatSupportCubit = CardChatSupportCubit(
        secureStorageProvider: getSecureStorage,
        matrixChat: MatrixChatImpl(),
        profileCubit: context.read<ProfileCubit>(),
        roomIdStoredKey: 'putIdHereIfNeededInFuture',
      );

      return BlocProvider(
        create: (_) => cardChatSupportCubit,
        child: StreamBuilder(
          stream: cardChatSupportCubit.unreadMessageCountStream,
          initialData: cardChatSupportCubit.unreadMessageCount,
          builder: (context, snapShot) {
            return CredentialsListPageItem(
              credentialModel: credentialModel,
              badgeCount: snapShot.data ?? 0,
              isDiscover: false,
              onTap: () {
                Navigator.of(context).push<void>(
                  CredentialsDetailsPage.route(
                    credentialModel: credentialModel,
                    cardChatSupportCubit: cardChatSupportCubit,
                  ),
                );
              },
            );
          },
        ),
      );
    } else {
      return CredentialsListPageItem(
        credentialModel: credentialModel,
        isDiscover: false,
        onTap: () {
          Navigator.of(context).push<void>(
            CredentialsDetailsPage.route(credentialModel: credentialModel),
          );
        },
      );
    }
  }
}

/// Asks [CredentialValidityCubit] for the validity of [credentialModel] once
/// shown, and shows it when known.
class _ValidityBadge extends StatefulWidget {
  const _ValidityBadge({required this.credentialModel});

  final CredentialModel credentialModel;

  @override
  State<_ValidityBadge> createState() => _ValidityBadgeState();
}

class _ValidityBadgeState extends State<_ValidityBadge> {
  @override
  void initState() {
    super.initState();
    context.read<CredentialValidityCubit>().check(widget.credentialModel);
  }

  @override
  Widget build(BuildContext context) {
    final status = context.select<CredentialValidityCubit, CredentialStatus?>(
      (cubit) => cubit.state[widget.credentialModel.id],
    );
    return CredentialValidityBadge(credentialStatus: status, small: true);
  }
}
