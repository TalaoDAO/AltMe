import 'dart:async';
import 'dart:convert';

import 'package:altme/app/app.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/l10n/l10n.dart';
import 'package:altme/oidc4vc/helper_function/get_payload.dart';
import 'package:altme/oidc4vc/helper_function/oidc4vp_prompt.dart';
import 'package:altme/oidc4vp_transaction/data/oidc4vp_transaction_factory.dart';
import 'package:altme/oidc4vp_transaction/domain/transaction_data.dart';
import 'package:altme/oidc4vp_transaction/presentation/oidc4_vp_transaction_page.dart';
import 'package:altme/scan/cubit/scan_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:jwt_decode/jwt_decode.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oidc4vc/oidc4vc.dart';
import 'package:trusted_list/trusted_list.dart';

Future<void> oidc4vpSiopV2AcceptHost({
  required Uri uri,
  required BuildContext context,
  required bool isDeveloperMode,
  required DioClient client,
  required bool showPrompt,
  required Issuer approvedIssuer,
}) async {
  final l10n = context.l10n;

  /// verification case
  final String? requestUri = uri.queryParameters['request_uri'];
  final String? request = uri.queryParameters['request'];
  late dynamic encodedData;
  Map<String, dynamic>? response;
  Map<String, dynamic>? jwtHeader;

  final oidc4vc = context.read<QRCodeScanCubit>().oidc4vc;
  final oidc4vp = Oidc4vpClientFactory.create(
    context
        .read<ProfileCubit>()
        .state
        .model
        .profileSetting
        .selfSovereignIdentityOptions
        .customOidc4vcProfile
        .oidc4vpDraft,
  );

  if (requestUri != null || request != null) {
    encodedData = await getPayload(
      client,
      oidc4vc,
      requestUri,
      request,
      requestUriMethod: uri.queryParameters['request_uri_method'],
    );
    response = JWTDecode().decodePayload(token: encodedData as String);
    jwtHeader = JWTDecode().decodeHeader(token: encodedData);
  }

  /// The verifier's client_metadata, for the logo on the consent sheet. A
  /// metadata that cannot be read only costs the logo.
  Map<String, dynamic>? clientMetadata;
  try {
    final inRequest = response?['client_metadata'];
    if (inRequest is Map<String, dynamic>) {
      clientMetadata = inRequest;
    } else if (inRequest is String) {
      clientMetadata = jsonDecode(inRequest) as Map<String, dynamic>;
    } else {
      clientMetadata = await getClientMetada(uri: uri, client: client);
    }
  } catch (_) {
    clientMetadata = null;
  }

  /// purpose, taken from the presentation_definition when it is embedded
  /// directly in the request (no extra network round-trip)
  String? purpose;
  try {
    final presentationDefinitionParam =
        uri.queryParameters['presentation_definition'];
    if (presentationDefinitionParam != null) {
      final pd =
          jsonDecode(presentationDefinitionParam) as Map<String, dynamic>;
      purpose = pd['purpose'] as String?;
    } else {
      final pd = response?['presentation_definition'];
      if (pd is Map<String, dynamic>) {
        purpose = pd['purpose'] as String?;
      } else if (pd is String) {
        final decodedPd = jsonDecode(pd) as Map<String, dynamic>;
        purpose = decodedPd['purpose'] as String?;
      }
    }
  } catch (_) {
    purpose = null;
  }

  if (isDeveloperMode) {
    late String formattedData;

    late String url;

    if (requestUri != null || request != null) {
      final clientId = getClientIdForPresentation(
        uri.queryParameters['client_id'],
      );

      url = getUpdatedUrlForSIOPV2OIC4VP(
        uri: uri,
        response: response!,
        clientId: clientId.toString(),
      );
      formattedData = await getFormattedStringOIDC4VPSIOPV2FromRequest(
        url: url,
        client: client,
        response: response,
      );
    } else if (uri.queryParameters['presentation_definition'] != null ||
        uri.queryParameters['presentation_definition_uri'] != null) {
      final Map<String, dynamic>? presentationDefinition =
          await getPresentationDefinition(uri: uri, client: client);
      final Map<String, dynamic>? clientMetaData = await getClientMetada(
        client: client,
        uri: uri,
      );
      formattedData = getFormattedStringOIDC4VPSIOPV2(
        '',
        uri.queryParameters,
        clientMetaData,
        presentationDefinition,
      );
    } else {
      throw Exception('Invalid Presentation Request');
    }

    LoadingView().hide();
    final bool moveAhead =
        await showDialog<bool>(
          context: context,
          builder: (_) {
            return DeveloperModeDialog(
              uri: uri,
              onDisplay: () async {
                final returnedValue = await Navigator.of(context).push<dynamic>(
                  JsonViewerPage.route(
                    title: l10n.display,
                    data: formattedData,
                  ),
                );

                if (returnedValue != null &&
                    returnedValue is bool &&
                    returnedValue) {
                  Navigator.of(context).pop(true);
                }
                return;
              },
              onSkip: () {
                Navigator.of(context).pop(true);
              },
            );
          },
        ) ??
        true;
    if (!moveAhead) return;
  }
  ProfileModel profile = context.read<ProfileCubit>().state.model;
  final trustedListEnabled =
      profile.profileSetting.walletSecurityOptions.trustedList;
  final trustedListUrl =
      profile.profileSetting.walletSecurityOptions.trustedListUrl ??
      Parameters.trustedListUrl;
  TrustedList? trustedList = profile.trustedList;
  late TrustedEntity? trustedEntity;
  if (trustedListEnabled) {
    try {
      if (trustedList == null) {
        profile = await context.read<ProfileCubit>().addTrustedList(
          trustedListUrl,
          profile,
        );
        trustedList = profile.trustedList;
      }

      // A null entry is the verdict "not trusted", not an error - the
      // verifier may be unlisted, unable to prove its certificate chain
      // against a listed root, or not registered for the credentials it
      // is asking for. The OIDC4VP generation knows which of those apply:
      // final-1.0 has no domain to match the verifier by, so it rests on
      // the request object's x5c alone.
      trustedEntity = oidc4vp.findTrustedVerifier(
        trustedList: trustedList!,
        clientId: uri.queryParameters['client_id'],
        encodedPresentation: encodedData as String?,
      );
    } catch (e) {
      context.read<QRCodeScanCubit>().emitError(error: e);
      return;
    }
  } else {
    trustedEntity = null;
  }
  if (response != null) {
    // The transaction page serves presentation_definition requests (crypto
    // payment, local signature). A DCQL request shows and binds its
    // transaction_data in the DCQL flow (QES approval).
    if (response.containsKey('transaction_data') &&
        !response.containsKey('dcql_query')) {
      LoadingView().hide();
      final transactionData = response['transaction_data'] as List<dynamic>;
      final transactionObjects = Oidc4vpTransactionFactory(
        transactionData: transactionData,
      );
      final transactions = TransactionData(
        transactionData: transactionData,
        transactions: transactionObjects.transactionList,
      );
      unawaited(context.read<ScanCubit>().addTransactionData(transactions));

      await Navigator.of(context).push<void>(
        Oidc4VpTransactionPage.route(
          trustedListEnabled: trustedListEnabled,
          trustedEntity: trustedEntity,
          uri: uri,
          showPrompt: showPrompt,
          client: client,
        ),
      );
      LoadingView().hide();
      return;
    }
  }
  await Oidc4VpPrompt(
    context: context,
    l10n: l10n,
    trustedListEnabled: trustedListEnabled,
    trustedEntity: trustedEntity,
    uri: uri,
    client: client,
    showPrompt: showPrompt,
    jwtHeader: jwtHeader,
    purpose: purpose,
    clientMetadata: clientMetadata,
  ).show();

  // Default action if there is no prompt

  LoadingView().hide();
}
