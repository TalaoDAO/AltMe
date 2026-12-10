import 'package:altme/app/app.dart';
import 'package:altme/credentials/credentials.dart';
import 'package:altme/dashboard/home/tab_bar/credentials/models/credential_model/credential_batch.dart';
import 'package:altme/dashboard/profile/profile.dart';
import 'package:altme/l10n/l10n.dart';
import 'package:altme/mdoc_proximity/cubit/mdoc_proximity_cubit.dart';
import 'package:altme/mdoc_proximity/helpers/mdoc_credential_model.dart';
import 'package:altme/mdoc_proximity/widgets/mdoc_request_view.dart';
import 'package:altme/mdoc_proximity/widgets/proximity_message.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mdoc_proximity/mdoc_proximity.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// Presents the wallet's mdocs to a reader in person (ISO/IEC 18013-5): the
/// device engagement QR code, then the reader's request.
///
/// The QR code names no document: the request, once it arrives, says which
/// ones the reader wants, and the wallet's mdocs that can answer are matched
/// to it then.
class MdocPresentView extends StatelessWidget {
  /// Creates the view.
  const MdocPresentView({super.key});

  @override
  Widget build(BuildContext context) {
    final canPresent = context.select<CredentialsCubit, bool>(
      (cubit) => cubit.state.credentials.any(
        (credential) => credential.canPresentInProximity,
      ),
    );
    if (!canPresent) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: ProximityMessage(
          icon: Icons.contactless_outlined,
          text: context.l10n.mdocPresentNoAttestation,
        ),
      );
    }
    return BlocProvider(
      create: (context) => MdocProximityCubit(
        proximity: MdocProximity(),
        credentials: () =>
            context.read<CredentialsCubit>().state.credentials.onePerBatch,
        onPresented: context.read<CredentialsCubit>().deleteConsumedCopies,
        trustedList: () {
          final profile = context.read<ProfileCubit>().state.model;
          return profile.profileSetting.walletSecurityOptions.trustedList
              ? profile.trustedList
              : null;
        },
        bleModes: () => context
            .read<ProfileCubit>()
            .state
            .model
            .profileSetting
            .selfSovereignIdentityOptions
            .proximityBleModes,
      )..start(),
      child: const MdocProximityView(),
    );
  }
}

/// The proximity session, one screen per state.
class MdocProximityView extends StatelessWidget {
  /// Creates the view.
  const MdocProximityView({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<MdocProximityCubit, MdocProximityState>(
      // Like an OIDC4VP presentation, success is a snackbar on the
      // dashboard rather than a screen of its own.
      listenWhen: (previous, current) =>
          current.session is ProximitySuccess &&
          previous.session is! ProximitySuccess,
      listener: (context, state) {
        AlertMessage.showStateMessage(
          context: context,
          stateMessage: StateMessage.success(
            messageHandler: ResponseMessage(
              message: ResponseString
                  .RESPONSE_STRING_SUCCESSFULLY_PRESENTED_YOUR_CREDENTIAL,
            ),
          ),
        );
        Navigator.popUntil(
          context,
          (route) => route.settings.name == AltMeStrings.dashBoardPage,
        );
      },
      builder: (context, state) {
        final cubit = context.read<MdocProximityCubit>();
        final session = state.session;
        // The request fills the tab with its own background and padding.
        if (session is ProximityRequest) {
          return MdocRequestView(
            documents: session.documents,
            candidates: state.candidates,
            reader: state.reader,
            onShare: cubit.approve,
            onDecline: () async {
              await cubit.decline();
              if (context.mounted) Navigator.of(context).pop();
            },
          );
        }
        return Padding(
          padding: const EdgeInsets.all(16),
          child: _sessionView(context, state),
        );
      },
    );
  }

  Widget _sessionView(BuildContext context, MdocProximityState state) {
    final l10n = context.l10n;
    final cubit = context.read<MdocProximityCubit>();
    return switch (state.session) {
      ProximityPreparing() => ProximityWaiting(l10n.mdocProximityPreparing),
      ProximityConnected() => ProximityWaiting(l10n.mdocProximityConnected),
      ProximitySending() => ProximityWaiting(l10n.mdocProximitySending),
      ProximityShowQrCode(:final uri) => _QrCode(uri: uri),
      ProximityBluetoothRequired(:final authorization) => ProximityMessage(
        icon: Icons.bluetooth_disabled,
        text: authorization
            ? l10n.mdocProximityBluetoothPermission
            : l10n.mdocProximityBluetoothOff,
        actions: [
          if (authorization)
            MyOutlinedButton(
              text: l10n.mdocProximityOpenSettings,
              onPressed: openAppSettings,
            ),
          MyElevatedButton(text: l10n.tryAgain, onPressed: cubit.restart),
        ],
      ),
      // Shown by build, before this switch.
      ProximityRequest() => const SizedBox.shrink(),
      // The listener pops back to the dashboard.
      ProximitySuccess() => const SizedBox.shrink(),
      ProximityFailure(:final reason, :final message) => ProximityMessage(
        icon: Icons.error_outline,
        text: switch (reason) {
          ProximityFailureReason.timeout => l10n.mdocProximityTimeout,
          ProximityFailureReason.readerDisconnected =>
            l10n.mdocProximityReaderDisconnected,
          ProximityFailureReason.error => l10n.mdocProximityError,
        },
        detail: message,
        actions: [
          MyElevatedButton(text: l10n.tryAgain, onPressed: cubit.restart),
          MyOutlinedButton(
            text: l10n.close,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    };
  }
}

class _QrCode extends StatelessWidget {
  const _QrCode({required this.uri});

  final String uri;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(context.l10n.mdocProximityScanQrCode, textAlign: TextAlign.center),
        const SizedBox(height: 20),
        Center(
          child: QrImageView(
            data: uri,
            size: 260,
            backgroundColor: Colors.white,
          ),
        ),
      ],
    );
  }
}
