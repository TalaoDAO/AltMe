import 'package:altme/app/app.dart';
import 'package:altme/credentials/cubit/credentials_cubit.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/dashboard/home/tab_bar/credentials/detail/helper_functions/delete_credential.dart';
import 'package:badges/badges.dart' as badges;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

class _BaseItem extends StatefulWidget {
  const _BaseItem({
    required this.child,
    required this.onTap,
    this.onLongPress,
    this.enabled = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool enabled;

  @override
  __BaseItemState createState() => __BaseItemState();
}

class __BaseItemState extends State<_BaseItem> {
  @override
  Widget build(BuildContext context) => Opacity(
    opacity: !widget.enabled ? 0.33 : 1,
    child: GestureDetector(
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: IntrinsicHeight(child: widget.child),
    ),
  );
}

class CredentialsListPageItem extends StatelessWidget {
  const CredentialsListPageItem({
    super.key,
    required this.credentialModel,
    required this.onTap,
    required this.isDiscover,
    this.selected,
    this.badgeCount = 0,
  });

  final CredentialModel credentialModel;
  final VoidCallback onTap;
  final bool? selected;
  final int badgeCount;
  final bool isDiscover;

  @override
  Widget build(BuildContext context) {
    return badgeCount > 0
        ? badges.Badge(
            stackFit: StackFit.expand,
            badgeContent: Text(
              badgeCount.toString(),
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            position: badges.BadgePosition.topEnd(end: 10, top: 30),
            child: CredentialsDisplayItem(
              credentialModel: credentialModel,
              onTap: onTap,
              selected: selected,
              isDiscover: isDiscover,
            ),
          )
        : CredentialsDisplayItem(
            credentialModel: credentialModel,
            onTap: onTap,
            selected: selected,
            isDiscover: isDiscover,
          );
  }
}

class CredentialsDisplayItem extends StatelessWidget {
  const CredentialsDisplayItem({
    super.key,
    required this.credentialModel,
    required this.onTap,
    required this.isDiscover,
    this.selected,
  });

  final CredentialModel credentialModel;
  final VoidCallback onTap;
  final bool? selected;
  final bool isDiscover;

  @override
  Widget build(BuildContext context) {
    final profileSetting = context
        .read<ProfileCubit>()
        .state
        .model
        .profileSetting;
    // A batch is shown as one card, with the number of copies left.
    final batchId = credentialModel.batchId;
    final copyCount = batchId == null
        ? 1
        : context.select<CredentialsCubit, int>(
            (cubit) => cubit.state.credentials
                .where((credential) => credential.batchId == batchId)
                .length,
          );
    final Widget display = selected == null
        ? CredentialDisplay(
            credentialModel: credentialModel,
            credDisplayType: CredDisplayType.List,
            profileSetting: profileSetting,
            isDiscover: isDiscover,
            showPortrait: true,
          )
        : DisplaySelectionElement(
            credentialModel: credentialModel,
            selected: selected,
            isDiscover: isDiscover,
          );
    return _BaseItem(
      enabled: true,
      onTap: onTap,
      onLongPress: credentialModel.disAllowDelete
          ? null
          : () => deleteCredential(context, credentialModel.id),
      child: copyCount > 1
          ? Stack(
              children: [
                display,
                Positioned(
                  right: 6,
                  bottom: 6,
                  child: BatchCountBadge(count: copyCount, small: true),
                ),
              ],
            )
          : display,
    );
  }
}

class DisplaySelectionElement extends StatelessWidget {
  const DisplaySelectionElement({
    super.key,
    required this.credentialModel,
    required this.isDiscover,
    this.selected,
  });

  final CredentialModel credentialModel;
  final bool? selected;
  final bool isDiscover;

  @override
  Widget build(BuildContext context) {
    final profileSetting = context
        .read<ProfileCubit>()
        .state
        .model
        .profileSetting;
    return CredentialSelectionPadding(
      child: Column(
        children: <Widget>[
          CredentialDisplay(
            credentialModel: credentialModel,
            credDisplayType: CredDisplayType.List,
            profileSetting: profileSetting,
            isDiscover: isDiscover,
            showPortrait: true,
          ),
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Icon(
                selected! ? Icons.check_box : Icons.check_box_outline_blank,
                size: 25,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
