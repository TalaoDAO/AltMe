import 'dart:convert';

import 'package:altme/app/shared/constants/secure_storage_keys.dart';
import 'package:altme/app/shared/helper_functions/helper_functions.dart';
import 'package:altme/app/shared/widget/button/my_elevated_button.dart';
import 'package:altme/dashboard/home/tab_bar/credentials/models/credential_model/credential_model.dart';
import 'package:altme/dashboard/profile/cubit/profile_cubit.dart';
import 'package:altme/dashboard/qr_code/qr_code_scan/cubit/qr_code_scan_cubit.dart';
import 'package:altme/l10n/l10n.dart';
import 'package:altme/oidc4vp_transaction/domain/oidc4vp_transaction.dart';
import 'package:altme/scan/cubit/scan_cubit.dart';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oidc4vc/oidc4vc.dart';

class SignatureAcceptButton extends StatelessWidget {
  const SignatureAcceptButton(this.signatureTransaction, {super.key});

  final SignatureTransaction signatureTransaction;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return MyElevatedButton(
      text: l10n.sign,
      onPressed: () async {
        /// prepare the transactions with the selected account
        final uri = context.read<QRCodeScanCubit>().state.uri!;

        final scanState = context.read<ScanCubit>().state;
        final credentialsToBePresented = <CredentialModel>[];

        /// add the jwtToken to the selectivedisclosureJwt of each credential
        ///
        final profileCubit = context.read<ProfileCubit>();

        final customOidc4vcProfile = profileCubit
            .state
            .model
            .profileSetting
            .selfSovereignIdentityOptions
            .customOidc4vcProfile;

        final didKeyType = customOidc4vcProfile.defaultDid;

        final privateKey = await fetchPrivateKey(
          profileCubit: profileCubit,
          didKeyType: didKeyType,
        );

        for (final credential in scanState.credentialsToBePresented!) {
          // Key Binding JWT

          final tokenParameters = TokenParameters(
            privateKey: jsonDecode(privateKey) as Map<String, dynamic>,
            did: '', // just added as it is required field
            mediaType: MediaType.selectiveDisclosure,
            clientType: ClientType
                .p256JWKThumprint, // just added as it is required field
            proofHeaderType: customOidc4vcProfile.proofHeader,
            clientId: '', // just added as it is required field
          );

          final iat = (DateTime.now().millisecondsSinceEpoch / 1000).round();
          var newJwt = credential.selectiveDisclosureJwt!;
          final sdHash = sh256Hash(newJwt);

          final nonce = uri.queryParameters['nonce'] ?? '';
          final clientId = uri.queryParameters['client_id'] ?? '';

          final documentDigest = signatureTransaction
              .transactionJson['signatureRequests'][0]['documentDigest'];
          final jwt = JWT({'documentDigest': documentDigest});

          final signature = jwt.sign(SecretKey(privateKey));
          // split the signature with separator .
          final splitSignature = signature.split('.');
          final documentSignature = {
            'format': 'jws-detached',
            'signature': '${splitSignature[0]}..${splitSignature[2]}',
            'documentDigest': documentDigest,
          };

          final payload = {
            'nonce': nonce,
            'aud': clientId,
            'iat': iat,
            'sd_hash': sdHash,
            'document_signature': documentSignature,
          };
          // In case of OIDC4VP transaction we need to add the hash of each
          // element of transactiondata into the payload

          // If there no cnf in the payload, then no need to add signature
          if (credential.data['cnf'] != null) {
            /// sign and get token
            // A credential issued with a Wallet Key Attestation is bound to
            // a key this wallet's usual private key never signs with
            // (Wallet Provider Protocol §12) - its key store signs the Key
            // Binding JWT directly, instead of handing out a raw key to
            // sign locally.
            final keyId = credential.keyId;
            final signer = keyId != null
                ? profileCubit.signerForCredentialKey(keyId)
                : null;

            final jwtToken = await signKeyBindingJwt(
              payload: payload,
              mediaType: MediaType.selectiveDisclosure,
              signer: signer,
              tokenParameters: signer == null ? tokenParameters : null,
            );

            newJwt = '$newJwt$jwtToken';
          }

          final CredentialModel newModel = credential.copyWith(
            selectiveDisclosureJwt: newJwt,
          );

          final credToBePresented = [newModel];

          credentialsToBePresented.addAll(credToBePresented);
        }

        final qrCodeScanCubit = context.read<QRCodeScanCubit>();

        /// present the credentials and run the transactions
        await context.read<ScanCubit>().credentialOfferOrPresent(
          uri: uri,
          credentialModel: scanState.credentialPresentation!,
          keyId: SecureStorageKeys.ssiKey,
          credentialsToBePresented: credentialsToBePresented,
          issuer: scanState.presentationIssuer!,
          qrCodeScanCubit: qrCodeScanCubit,
        );
        Navigator.of(context).pop();
      },
    );
  }
}
