import 'dart:async';
import 'dart:convert';

import 'package:altme/ai/widget/ai_request_analysis_button.dart';
import 'package:altme/app/app.dart';
import 'package:altme/connection_bridge/connection_bridge.dart';
import 'package:altme/credentials/credentials.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/dashboard/home/tab_bar/credentials/present/pick/credential_manifest/helpers/apply_submission_requirements.dart';
import 'package:altme/dashboard/home/tab_bar/credentials/present/pick/dcql_query/dcql_query_pick_page.dart';
import 'package:altme/deep_link/deep_link.dart';
import 'package:altme/enterprise/cubit/enterprise_cubit.dart';
import 'package:altme/mdoc_proximity/view/mdoc_reader_page.dart';
import 'package:altme/oidc4vc/helper_function/get_issuance_data.dart';
import 'package:altme/oidc4vc/helper_function/resolve_issuer_display.dart';
import 'package:altme/oidc4vc/helper_function/vc_jwt_credential.dart';
import 'package:altme/oidc4vc/model/credential_acceptance_data.dart';
import 'package:altme/oidc4vc/model/verifier_trust_info.dart';
import 'package:altme/oidc4vc/oidc4vc.dart';
import 'package:altme/query_by_example/query_by_example.dart';
import 'package:altme/scan/scan.dart';
import 'package:altme/wallet/cubit/wallet_cubit.dart';
import 'package:beacon_flutter/beacon_flutter.dart';
import 'package:bloc/bloc.dart';
import 'package:credential_manifest/credential_manifest.dart';
import 'package:dio/dio.dart';
import 'package:equatable/equatable.dart';
import 'package:json_annotation/json_annotation.dart';
import 'package:json_path/json_path.dart';
import 'package:jwt_decode/jwt_decode.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oidc4vc/oidc4vc.dart';
import 'package:protocol_trace/protocol_trace.dart';
import 'package:secure_storage/secure_storage.dart';

part 'qr_code_scan_cubit.g.dart';
part 'qr_code_scan_state.dart';

class QRCodeScanCubit extends Cubit<QRCodeScanState> {
  QRCodeScanCubit({
    required this.client,
    required this.scanCubit,
    required this.profileCubit,
    required this.credentialsCubit,
    required this.queryByExampleCubit,
    required this.deepLinkCubit,
    required this.jwtDecode,
    required this.beacon,
    required this.walletConnectCubit,
    required this.secureStorageProvider,
    required this.oidc4vc,
    required this.walletCubit,
    required this.enterpriseCubit,
    this.resolvePolicy = ProfilePolicyContext.resolve,
  }) : super(const QRCodeScanState());

  final DioClient client;
  final ScanCubit scanCubit;
  final ProfileCubit profileCubit;
  final CredentialsCubit credentialsCubit;
  final QueryByExampleCubit queryByExampleCubit;
  final DeepLinkCubit deepLinkCubit;
  final JWTDecode jwtDecode;
  final Beacon beacon;
  final WalletConnectCubit walletConnectCubit;
  final SecureStorageProvider secureStorageProvider;
  OIDC4VCIClient oidc4vc;
  final WalletCubit walletCubit;
  final EnterpriseCubit enterpriseCubit;

  /// The profile policy of a flow, resolved when the flow starts.
  final Future<ProfilePolicyContext> Function(ProfileModel model) resolvePolicy;

  final log = getLogger('QRCodeScanCubit');

  /// Collects the wallet's deferred credentials while the app runs; the
  /// credentials listener tells it which cards are pending.
  late final deferredCredentialPoller = DeferredCredentialPoller(
    fetch: _collectDeferredCredential,
  );

  @override
  Future<void> close() async {
    //cancel streams
    deferredCredentialPoller.dispose();
    final closeFuture = super.close();
    return closeFuture;
  }

  /// Asks the issuer of [credentialModel], a pending card, for its
  /// credential, without showing anything: see [DeferredCredentialPoller].
  Future<Duration?> _collectDeferredCredential(
    CredentialModel credentialModel,
  ) => getAndAddDefferedCredential(
    credentialModel: credentialModel,
    credentialsCubit: credentialsCubit,
    issuer: credentialModel.pendingInfo!.issuer,
    oidc4vc: Oidc4vciClientFactory.create(
      profileCubit
          .state
          .model
          .profileSetting
          .selfSovereignIdentityOptions
          .customOidc4vcProfile
          .oidc4vciDraft,
    ),
    jwtDecode: jwtDecode,
    blockchainType: walletCubit.state.currentAccount?.blockchainType,
    qrCodeScanCubit: this,
    profileCubit: profileCubit,
    confirm: false,
  );

  Future<void> process({required String? scannedResponse}) async {
    log.i('processing scanned qr code - $scannedResponse');
    goBack();
    await Future<void>.delayed(const Duration(milliseconds: 1000));
    emit(state.loading(isScan: true));
    try {
      if (scannedResponse != null &&
          scannedResponse.toLowerCase().startsWith('mdoc:')) {
        /// ISO 18013-5 device engagement shown by a holder: read it in
        /// person, over BLE, without internet
        emit(
          state.copyWith(
            qrScanStatus: QrScanStatus.success,
            route: MdocReaderPage.route(qrUri: scannedResponse),
          ),
        );
        return;
      }

      final isInternetAvailable = await isConnectedToInternet();
      if (!isInternetAvailable) {
        throw NetworkException(
          message: NetworkError.NETWORK_ERROR_NO_INTERNET_CONNECTION,
        );
      }

      if (scannedResponse == null || scannedResponse.isEmpty) {
        throw ResponseMessage(
          message: ResponseString.RESPONSE_STRING_THIS_QR_CODE_IS_NOT_SUPPORTED,
        );
      } else if (scannedResponse.startsWith('tezos://')) {
        /// beacon
        final String pairingRequest = Uri.parse(
          scannedResponse,
        ).queryParameters['data'].toString();

        await beacon.pair(pairingRequest: pairingRequest);
        emit(state.copyWith(qrScanStatus: QrScanStatus.goBack));
      } else if (scannedResponse.startsWith('wc:') ||
          scannedResponse.startsWith('wc-altme:')) {
        /// wallet connect
        await walletConnectCubit.connect(scannedResponse);
        emit(state.copyWith(qrScanStatus: QrScanStatus.goBack));
      } else if (scannedResponse.startsWith(
        '${Parameters.universalLink}?uri=',
      )) {
        final url = Uri.decodeFull(
          scannedResponse.substring('${Parameters.universalLink}?uri='.length),
        );
        await verify(uri: Uri.parse(url));
      } else if (scannedResponse.startsWith('configuration://?')) {
        /// enterprise
        final uri = Uri.parse(scannedResponse);
        emit(state.copyWith(qrScanStatus: QrScanStatus.goBack));
        await enterpriseCubit.requestTheConfiguration(uri: uri);
      } else {
        final uri = Uri.parse(scannedResponse);
        await verify(uri: uri);
      }
    } on FormatException {
      log.i('Format Exception');
      emitError(
        error: ResponseMessage(
          message: ResponseString.RESPONSE_STRING_THIS_QR_CODE_IS_NOT_SUPPORTED,
        ),
        callToAction: AiRequestAnalysisButton(link: scannedResponse.toString()),
      );
    } catch (e, s) {
      log.e('Error -$e, stack: $s');
      emitError(
        error: e,
        callToAction: AiRequestAnalysisButton(link: scannedResponse.toString()),
      );
    }
  }

  Future<void> deepLink() async {
    final deepLinkUrl = deepLinkCubit.state;
    if (deepLinkUrl != '') {
      emit(state.loading(isScan: false));
      deepLinkCubit.resetDeepLink();
      await process(scannedResponse: deepLinkUrl);
    }
  }

  void emitError({required dynamic error, Widget? callToAction}) {
    traceFlowFailure(error);
    final messageHandler = getMessageHandler(error);

    emit(
      state.error(
        message: StateMessage.error(
          messageHandler: messageHandler,
          showDialog: true,
          callToAction:
              profileCubit.state.model.isDeveloperMode &&
                  Parameters.isAIServiceEnabled
              ? callToAction
              : null,
        ),
      ),
    );
  }

  Future<void> verify({required Uri uri, bool? isScan}) async {
    emit(
      state.copyWith(
        uri: uri,
        qrScanStatus: QrScanStatus.loading,
        isScan: isScan,
      ),
    );

    // A new request: its request_uri is fetched once, from here on.
    forgetRequestObjects();

    // Debug builds: one protocol trace file per scanned flow.
    ProtocolTrace.current?.beginFlow(
      isSiopV2OrOidc4VpUrl(uri)
          ? 'Credential presentation'
          : uri.queryParameters.containsKey('credential_offer') ||
                uri.queryParameters.containsKey('credential_offer_uri')
          ? 'Credential issuance'
          : 'QR code scan',
    );

    try {
      /// SIOPV2 : wallet returns an id_token which is a simple jwt

      /// OIDC4VP : wallet returns one or several VP according to the request :
      /// the complex part is the syntax of teh request inside teh
      /// presentation_definition as the verifier can request with AND / OR as :
      /// i want to see your Passport OR your ID card AND your email pass...

      if (isSiopV2OrOidc4VpUrl(uri)) {
        /// verfier case

        await enforcePresentationPolicy(uri);

        final String? requestUri = state.uri?.queryParameters['request_uri'];
        final String? request = state.uri?.queryParameters['request'];

        /// check if request uri is provided or not
        if (requestUri != null || request != null) {
          /// verifier side (oidc4vp) or (siopv2 oidc4vc) with request_uri
          /// verify the encoded data first
          await verifyJWTBeforeLaunchingOIDC4VPANDSIOPV2Flow();
          return;
        } else {
          emit(state.acceptHost());
        }
      } else {
        emit(state.acceptHost());
      }
    } catch (e) {
      log.e(e);
      emitError(error: e);
    }
  }

  Future<void> acceptOidc4vci({
    required Oidc4vcParameters oidc4vcParameters,
    required Issuer approvedIssuer,
    required QRCodeScanCubit qrCodeScanCubit,
  }) async {
    emit(state.loading());
    final log = getLogger('QRCodeScanCubit - accept');

    late final dynamic data;

    final customOidc4vcProfile = profileCubit
        .state
        .model
        .profileSetting
        .selfSovereignIdentityOptions
        .customOidc4vcProfile;

    try {
      if (oidc4vcParameters.oidc4vcType != null) {
        /// issuer side (oidc4VCI)

        await startOIDC4VCCredentialIssuance(
          qrCodeScanCubit: qrCodeScanCubit,
          oidc4vcParameters: oidc4vcParameters,
        );
        return;
      }

      if (isSiopV2OrOidc4VpUrl(oidc4vcParameters.initialUri)) {
        await startSIOPV2OIDC4VPProcess(oidc4vcParameters.initialUri);
        return;
      }

      /// did credential addition and presentation
      final dynamic response = await client.get(
        oidc4vcParameters.initialUri.toString(),
      );
      data = response is String ? jsonDecode(response) : response;

      log.i('data - $data');
      if (data['credential_manifest'] != null) {
        log.i('credential_manifest is not null');
        final CredentialManifest credentialManifest =
            CredentialManifest.fromJson(
              data['credential_manifest'] as Map<String, dynamic>,
            );
        final PresentationDefinition? presentationDefinition =
            credentialManifest.presentationDefinition;

        final isPresentable = await isVCPresentable(
          presentationDefinition: presentationDefinition,
          clientMetaData: null,
          formatsSupported: customOidc4vcProfile.formatsSupported ?? [],
        );

        if (!isPresentable) {
          emit(
            state.copyWith(
              qrScanStatus: QrScanStatus.idle,
              message: const StateMessage.info(
                stringMessage: 'The credential requested has not been found',
                showDialog: true,
              ),
            ),
          );
          return;
        }
      }

      switch (data['type']) {
        case 'CredentialOffer':
          log.i('Credential Offer');
          emit(
            state.copyWith(
              qrScanStatus: QrScanStatus.success,
              route: CredentialsReceivePage.route(
                uri: oidc4vcParameters.initialUri,
                preview: data as Map<String, dynamic>,
                issuer: approvedIssuer,
              ),
            ),
          );

        case 'VerifiablePresentationRequest':
          if (data['query'] != null) {
            final query = Query.fromJson(
              data['query'].first as Map<String, dynamic>,
            );

            for (final credentialQuery in query.credentialQuery) {
              final String? credentialName = credentialQuery.example?.type;

              if (credentialName == null) {
                continue;
              }

              final credentialSubjectType = getCredTypeFromName(credentialName);

              final isPresentable = await isCredentialPresentable(
                credentialSubjectType: credentialSubjectType,
                formatsSupported: customOidc4vcProfile.formatsSupported ?? [],
              );

              if (!isPresentable) {
                emit(
                  state.copyWith(
                    qrScanStatus: QrScanStatus.idle,
                    message: const StateMessage.info(
                      stringMessage:
                          'The credential requested has not been found',
                      showDialog: true,
                    ),
                  ),
                );
                return;
              }

              queryByExampleCubit.setQueryByExampleCubit(query);

              log.i(data['query']);
              if (data['query'].first['type'] == 'DIDAuth') {
                log.i('DIDAuth');
                await scanCubit.askPermissionDIDAuthCHAPI(
                  keyId: SecureStorageKeys.ssiKey,
                  done: (done) {
                    log.i('done');
                  },
                  uri: oidc4vcParameters.initialUri,
                  challenge: data['challenge'] as String,
                  domain: data['domain'] as String,
                );
                emit(state.copyWith(qrScanStatus: QrScanStatus.idle));
              } else if (data['query'].first['type'] == 'QueryByExample') {
                log.i('QueryByExample');
                emit(
                  state.copyWith(
                    qrScanStatus: QrScanStatus.success,
                    route: QueryByExamplePresentPage.route(
                      uri: oidc4vcParameters.initialUri,
                      preview: data as Map<String, dynamic>,
                      issuer: approvedIssuer,
                    ),
                  ),
                );
              } else {
                throw ResponseMessage(
                  message:
                      ResponseString.RESPONSE_STRING_UNIMPLEMENTED_QUERY_TYPE,
                );
              }
            }
          } else {
            emit(
              state.copyWith(
                qrScanStatus: QrScanStatus.success,
                route: QueryByExamplePresentPage.route(
                  uri: oidc4vcParameters.initialUri,
                  preview: data as Map<String, dynamic>,
                  issuer: approvedIssuer,
                ),
              ),
            );
          }
        case 'object':
          log.i('object');
          emit(
            state.copyWith(
              qrScanStatus: QrScanStatus.success,
              route: CredentialsReceivePage.route(
                uri: oidc4vcParameters.initialUri,
                preview: data as Map<String, dynamic>,
                issuer: approvedIssuer,
              ),
            ),
          );

        default:
          throw ResponseMessage(
            message: ResponseString.RESPONSE_STRING_SCAN_UNSUPPORTED_MESSAGE,
          );
      }
    } catch (e) {
      log.e('An error occurred while connecting to the server. $e');
      emitError(
        error: e,
        callToAction: AiRequestAnalysisButton(
          link: oidc4vcParameters.initialUri.toString(),
        ),
      );
    }
  }

  Future<void> accept({
    required Issuer approvedIssuer,
    required QRCodeScanCubit qrCodeScanCubit,
    required dynamic credentialOfferJson,
    required OpenIdConfiguration? openIdConfiguration,
    required String? issuer,
    required String? preAuthorizedCode,
    required Uri uri,
    OIDC4VCType? oidcType,
  }) async {
    emit(state.loading());
    final log = getLogger('QRCodeScanCubit - accept');

    late final dynamic data;

    final customOidc4vcProfile = profileCubit
        .state
        .model
        .profileSetting
        .selfSovereignIdentityOptions
        .customOidc4vcProfile;

    try {
      if (isSiopV2OrOidc4VpUrl(uri)) {
        await startSIOPV2OIDC4VPProcess(uri);
        return;
      }

      /// did credential addition and presentation
      final dynamic response = await client.get(uri.toString());
      data = response is String ? jsonDecode(response) : response;

      log.i('data - $data');
      if (data['credential_manifest'] != null) {
        log.i('credential_manifest is not null');
        final CredentialManifest credentialManifest =
            CredentialManifest.fromJson(
              data['credential_manifest'] as Map<String, dynamic>,
            );
        final PresentationDefinition? presentationDefinition =
            credentialManifest.presentationDefinition;

        final isPresentable = await isVCPresentable(
          presentationDefinition: presentationDefinition,
          clientMetaData: null,
          formatsSupported: customOidc4vcProfile.formatsSupported ?? [],
        );

        if (!isPresentable) {
          emit(
            state.copyWith(
              qrScanStatus: QrScanStatus.idle,
              message: const StateMessage.info(
                stringMessage: 'The credential requested has not been found',
                showDialog: true,
              ),
            ),
          );
          return;
        }
      }

      switch (data['type']) {
        case 'CredentialOffer':
          log.i('Credential Offer');
          emit(
            state.copyWith(
              qrScanStatus: QrScanStatus.success,
              route: CredentialsReceivePage.route(
                uri: uri,
                preview: data as Map<String, dynamic>,
                issuer: approvedIssuer,
              ),
            ),
          );

        case 'VerifiablePresentationRequest':
          if (data['query'] != null) {
            final query = Query.fromJson(
              data['query'].first as Map<String, dynamic>,
            );

            for (final credentialQuery in query.credentialQuery) {
              final String? credentialName = credentialQuery.example?.type;

              if (credentialName == null) {
                continue;
              }

              final credentialSubjectType = getCredTypeFromName(credentialName);

              final isPresentable = await isCredentialPresentable(
                credentialSubjectType: credentialSubjectType,
                formatsSupported: customOidc4vcProfile.formatsSupported ?? [],
              );

              if (!isPresentable) {
                emit(
                  state.copyWith(
                    qrScanStatus: QrScanStatus.idle,
                    message: const StateMessage.info(
                      stringMessage:
                          'The credential requested has not been found',
                      showDialog: true,
                    ),
                  ),
                );
                return;
              }

              queryByExampleCubit.setQueryByExampleCubit(query);

              log.i(data['query']);
              if (data['query'].first['type'] == 'DIDAuth') {
                log.i('DIDAuth');
                await scanCubit.askPermissionDIDAuthCHAPI(
                  keyId: SecureStorageKeys.ssiKey,
                  done: (done) {
                    log.i('done');
                  },
                  uri: uri,
                  challenge: data['challenge'] as String,
                  domain: data['domain'] as String,
                );
                emit(state.copyWith(qrScanStatus: QrScanStatus.idle));
              } else if (data['query'].first['type'] == 'QueryByExample') {
                log.i('QueryByExample');
                emit(
                  state.copyWith(
                    qrScanStatus: QrScanStatus.success,
                    route: QueryByExamplePresentPage.route(
                      uri: uri,
                      preview: data as Map<String, dynamic>,
                      issuer: approvedIssuer,
                    ),
                  ),
                );
              } else {
                throw ResponseMessage(
                  message:
                      ResponseString.RESPONSE_STRING_UNIMPLEMENTED_QUERY_TYPE,
                );
              }
            }
          } else {
            emit(
              state.copyWith(
                qrScanStatus: QrScanStatus.success,
                route: QueryByExamplePresentPage.route(
                  uri: uri,
                  preview: data as Map<String, dynamic>,
                  issuer: approvedIssuer,
                ),
              ),
            );
          }
        case 'object':
          log.i('object');
          emit(
            state.copyWith(
              qrScanStatus: QrScanStatus.success,
              route: CredentialsReceivePage.route(
                uri: uri,
                preview: data as Map<String, dynamic>,
                issuer: approvedIssuer,
              ),
            ),
          );

        default:
          throw ResponseMessage(
            message: ResponseString.RESPONSE_STRING_SCAN_UNSUPPORTED_MESSAGE,
          );
      }
    } catch (e) {
      log.e('An error occurred while connecting to the server. $e');
      emitError(
        error: e,
        callToAction: AiRequestAnalysisButton(link: uri.toString()),
      );
    }
  }

  Future<void> startOIDC4VCCredentialIssuance({
    required Oidc4vcParameters oidc4vcParameters,
    required QRCodeScanCubit qrCodeScanCubit,
  }) async {
    emit(
      state.copyWith(
        uri: Uri.parse(oidc4vcParameters.initialUri.toString()),
        qrScanStatus: QrScanStatus.loading,
      ),
    );

    final customOidc4vcProfile = profileCubit
        .state
        .model
        .profileSetting
        .selfSovereignIdentityOptions
        .customOidc4vcProfile;

    if (oidc4vcParameters.userPinRequired) {
      emit(
        state.copyWith(
          qrScanStatus: QrScanStatus.success,
          route: UserPinPage.route(
            txCode: oidc4vcParameters.txCode,
            onCancel: () {
              goBack();
            },
            onProceed: (String pinCode) async {
              String? userPin;
              String? txCodeData;

              if (oidc4vcParameters.txCode != null) {
                txCodeData = pinCode;
              } else {
                userPin = pinCode;
              }
              await initiateOIDC4VCCredentialIssuance(
                credentialsCubit: credentialsCubit,
                qrCodeScanCubit: qrCodeScanCubit,
                secureStorageProvider: getSecureStorage,
                dioClient: client,
                userPin: userPin,
                txCode: txCodeData,
                cryptoHolderBinding: customOidc4vcProfile.cryptoHolderBinding,
                profileCubit: profileCubit,
                oidc4vcParameters: oidc4vcParameters,
              );
            },
          ),
        ),
      );
      return;
    }

    await initiateOIDC4VCCredentialIssuance(
      credentialsCubit: credentialsCubit,
      qrCodeScanCubit: qrCodeScanCubit,
      secureStorageProvider: getSecureStorage,
      dioClient: client,
      userPin: null,
      txCode: null,
      cryptoHolderBinding: customOidc4vcProfile.cryptoHolderBinding,
      profileCubit: profileCubit,
      oidc4vcParameters: oidc4vcParameters,
    );
  }

  Future<void> checkUri(Uri oldUri) async {
    final String? requestUri = oldUri.queryParameters['request_uri'];
    final String? request = oldUri.queryParameters['request'];
    final String? clientId = oldUri.queryParameters['client_id'];

    /// check if request uri is provided or not
    if (requestUri != null || request != null) {
      late dynamic encodedData;

      if (request != null) {
        encodedData = request;
      } else if (requestUri != null) {
        encodedData = await fetchRequestUriPayload(
          url: requestUri,
          client: client,
          oidc4vc: oidc4vc,
          requestUriMethod: oldUri.queryParameters['request_uri_method'],
        );
      }

      /// verifier side (oidc4vp) or (siopv2 oidc4vc) with request_uri
      /// afer verification process
      final Map<String, dynamic> response = jwtDecode.decodePayload(
        token: encodedData as String,
      );

      final String newUrl = getUpdatedUrlForSIOPV2OIC4VP(
        uri: oldUri,
        response: response,
        clientId: clientId.toString(),
      );

      emit(
        state.copyWith(
          uri: Uri.parse(newUrl),
          qrScanStatus: QrScanStatus.loading,
        ),
      );
      log.i('uri - $newUrl');
    }
  }

  void checkQueryParameters(
    List<String> keys,
    String responseType, [
    String? clientId,
  ]) {
    if (!keys.contains('response_type')) {
      final error = {
        'error': 'invalid_request',
        'error_description': 'The response_type is missing.',
      };
      unawaited(scanCubit.sendErrorToServer(uri: state.uri!, data: error));
      throw ResponseMessage(data: error);
    } else if (!keys.contains('client_id')) {
      final error = {
        'error': 'invalid_request',
        'error_description': 'The client_id is missing.',
      };
      unawaited(scanCubit.sendErrorToServer(uri: state.uri!, data: error));
      throw ResponseMessage(data: error);
    }

    final String? responseMode = state.uri!.queryParameters['response_mode'];
    final bool correctResponeMode =
        responseMode != null &&
        (responseMode == 'post' ||
            responseMode == 'direct_post' ||
            responseMode == 'direct_post.jwt');

    /// check response mode value
    if (!correctResponeMode) {
      final error = {
        'error': 'unsupported_response_type',
        'error_description': 'The response mode is not supported.',
      };
      unawaited(scanCubit.sendErrorToServer(uri: state.uri!, data: error));
      throw ResponseMessage(data: error);
    }

    final bool isSecurityHigh = profileCubit
        .state
        .model
        .profileSetting
        .selfSovereignIdentityOptions
        .customOidc4vcProfile
        .securityLevel;

    final registration = state.uri!.queryParameters['registration'];

    if (registration != null) {
      final registrationMap = jsonDecode(registration) as Map<String, dynamic>;
      final data =
          registrationMap['subject_syntax_types_supported'] as List<dynamic>;
      if (!data.contains('did:key')) {
        if (isSecurityHigh) {
          final error = {
            'error': 'unsupported_response_type',
            'error_description': 'The subject syntax type is not supported.',
          };
          unawaited(scanCubit.sendErrorToServer(uri: state.uri!, data: error));
          throw ResponseMessage(data: error);
        }
      }
    }

    final redirectUri = state.uri!.queryParameters['redirect_uri'];
    final responseUri = state.uri!.queryParameters['response_uri'];

    final isClientIdUrl = isURL(clientId.toString());

    /// id_token only
    if (isIDTokenOnly(responseType)) {
      if (redirectUri == null && responseUri == null) {
        final error = {
          'error': 'invalid_request',
          'error_description': 'Only response_uri or redirect_uri is required.',
        };
        unawaited(scanCubit.sendErrorToServer(uri: state.uri!, data: error));
        throw ResponseMessage(data: error);
      }

      if (isSecurityHigh && !keys.contains('nonce')) {
        final error = {
          'error': 'invalid_request',
          'error_description': 'The nonce is missing.',
        };
        unawaited(scanCubit.sendErrorToServer(uri: state.uri!, data: error));
        throw ResponseMessage(data: error);
      }
    }

    /// contain vp_token but may or may not contain id_token
    if (hasVPToken(responseType)) {
      if (!keys.contains('nonce')) {
        final error = {
          'error': 'invalid_request',
          'error_description': 'The nonce is missing.',
        };
        unawaited(scanCubit.sendErrorToServer(uri: state.uri!, data: error));
        throw ResponseMessage(data: error);
      }

      // OpenID4VP 1.0 §8.2, which §8.3.1 extends to the encrypted
      // `direct_post.jwt`: a redirect_uri must not come with these modes'
      // response_uri.
      if (responseMode == 'direct_post' || responseMode == 'direct_post.jwt') {
        final bothPresent = redirectUri != null && responseUri != null;
        final bothAbsent = redirectUri == null && responseUri == null;

        if (bothAbsent) {
          final error = {
            'error': 'invalid_request',
            'error_description':
                'The response_uri and redirect_uri are missing.',
          };
          unawaited(scanCubit.sendErrorToServer(uri: state.uri!, data: error));
          throw ResponseMessage(data: error);
        }

        if (bothPresent) {
          final error = {
            'error': 'invalid_request',
            'error_description':
                'Only response_uri or redirect_uri is required.',
          };
          unawaited(scanCubit.sendErrorToServer(uri: state.uri!, data: error));
          throw ResponseMessage(data: error);
        }
      }

      if (isSecurityHigh &&
          responseUri != null &&
          isClientIdUrl &&
          !responseUri.contains(clientId.toString())) {
        final error = {
          'error': 'invalid_request',
          'error_description': 'The client_id must be equal to response_uri.',
        };
        unawaited(scanCubit.sendErrorToServer(uri: state.uri!, data: error));
        throw ResponseMessage(data: error);
      }
    }

    /// contain vp_token or id_token
    if (hasIDTokenOrVPToken(responseType)) {
      if (isSecurityHigh &&
          redirectUri != null &&
          isClientIdUrl &&
          !redirectUri.contains(clientId.toString())) {
        final error = {
          'error': 'invalid_request',
          'error_description': 'The client_id must be equal to redirect_uri.',
        };
        unawaited(scanCubit.sendErrorToServer(uri: state.uri!, data: error));
        throw ResponseMessage(data: error);
      }
    }
  }

  Future<(String, List<String>)> preparePresentationProcess(Uri oldUri) async {
    final String? clientId = oldUri.queryParameters['client_id'];

    /// check and update uri if needed
    await checkUri(oldUri);
    final responseType = state.uri?.queryParameters['response_type'] ?? '';

    /// check required keys available or not
    final keys = <String>[];
    state.uri?.queryParameters.forEach((key, value) => keys.add(key));
    checkQueryParameters(keys, responseType, clientId);
    return (responseType, keys);
  }

  Future<void> startSIOPV2OIDC4VPProcess(
    Uri oldUri, {
    VerifierTrustInfo? verifierTrustInfo,
  }) async {
    final (responseType, keys) = await preparePresentationProcess(oldUri);
    log.i('responseType - $responseType');
    if (isIDTokenOnly(responseType)) {
      /// verifier side (siopv2)
      emit(state.copyWith(qrScanStatus: QrScanStatus.siopV2));
    } else if (isVPTokenOnly(responseType) ||
        isIDTokenAndVPToken(responseType)) {
      /// responseType == 'vp_token' => verifier side (oidc4vp)
      ///
      /// responseType == 'id_token vp_token' => verifier side (oidc4vp)
      /// or (oidc4vp and siopv2)

      await launchOIDC4VPFlow(
        keys: keys,
        uri: state.uri!,
        verifierTrustInfo: verifierTrustInfo,
      );
    } else {
      final error = {
        'error': 'invalid_request',
        'error_description':
            'The response type supported is id_token, or vp_token or both.',
      };
      unawaited(scanCubit.sendErrorToServer(uri: state.uri!, data: error));
      throw ResponseMessage(data: error);
    }
  }

  Future<void> startOIDC4VCDeferedCredentialIssuance({
    required CredentialModel credentialModel,
    required QRCodeScanCubit qrCodeScanCubit,
  }) async {
    // Asked by hand: no poll in the meantime.
    deferredCredentialPoller.stop(credentialModel.id);
    try {
      emit(state.loading());

      final url = credentialModel.pendingInfo!.url;

      final customOidc4vcProfile = profileCubit
          .state
          .model
          .profileSetting
          .selfSovereignIdentityOptions
          .customOidc4vcProfile;
      final oidc4vciDraft = customOidc4vcProfile.oidc4vciDraft;

      final oidc4vc = Oidc4vciClientFactory.create(oidc4vciDraft);

      final oidc4vcParameters = await getIssuanceData(
        url: url,
        client: client,
        oidc4vc: oidc4vc,
        oidc4vciDraftType: oidc4vciDraft,
        useOAuthAuthorizationServerLink: useOauthServerAuthEndPoint(
          profileCubit.state.model,
        ),
      );

      await handleErrorForOidc4Vci(
        oidc4vcParameters: oidc4vcParameters,
        didKeyType: customOidc4vcProfile.defaultDid,
        clientType: customOidc4vcProfile.clientType,
      );

      final wait = await getAndAddDefferedCredential(
        credentialModel: credentialModel,
        credentialsCubit: credentialsCubit,
        issuer: oidc4vcParameters.issuer,
        oidc4vc: oidc4vc,
        jwtDecode: jwtDecode,
        blockchainType: walletCubit.state.currentAccount?.blockchainType,
        qrCodeScanCubit: qrCodeScanCubit,
        profileCubit: profileCubit,
      );
      if (wait != null) {
        // Not issued yet: say so, and keep polling.
        deferredCredentialPoller.resume(credentialModel, wait);
        emit(
          state.copyWith(
            qrScanStatus: QrScanStatus.idle,
            message: StateMessage.info(
              messageHandler: ResponseMessage(
                message: ResponseString
                    .RESPONSE_STRING_credentialIssuanceIsStillPending,
              ),
            ),
          ),
        );
      }
    } catch (e) {
      emitError(error: e);
    }
  }

  Future<bool> isVCPresentable({
    required List<VCFormatType> formatsSupported,
    required PresentationDefinition? presentationDefinition,
    required Map<String, dynamic>? clientMetaData,
  }) async {
    if (presentationDefinition != null &&
        presentationDefinition.inputDescriptors.isNotEmpty) {
      final newPresentationDefinition = applySubmissionRequirements(
        presentationDefinition,
      );

      final credentialList = credentialsCubit.state.credentials.onePerBatch;
      for (
        var index = 0;
        index < newPresentationDefinition.inputDescriptors.length;
        index++
      ) {
        final filteredCredentialList = getCredentialsFromPresentationDefinition(
          presentationDefinition: newPresentationDefinition,
          credentialList: List.from(credentialList),
          inputDescriptorIndex: index,
          clientMetaData: clientMetaData,
          formatsSupported: formatsSupported,
          profileType: profileCubit.state.model.profileType,
        );
        if (filteredCredentialList.isEmpty) {
          return false;
        }
      }
    }
    return true;
  }

  /// Shows the fetched-but-not-yet-recorded credentials for the user to
  /// pick which ones to keep.
  void navigateToOidc4vcCredentialPickPage({
    required List<CredentialAcceptanceItem> items,
    required String issuerName,
    required bool isTrusted,
    required Uri uri,
    required Oidc4vcParameters oidc4vcParameters,
    String? issuerLogoUri,
  }) {
    emit(
      state.copyWith(
        qrScanStatus: QrScanStatus.success,
        route: Oidc4vcCredentialPickPage.route(
          items: items,
          issuerName: issuerName,
          issuerLogoUri: issuerLogoUri,
          isTrusted: isTrusted,
          uri: uri,
          oidc4vcParameters: oidc4vcParameters,
        ),
      ),
    );
  }

  //Completer<bool>? missingCredentialCompleter;

  Future<void> launchOIDC4VPFlow({
    required List<String> keys,
    required Uri uri,
    VerifierTrustInfo? verifierTrustInfo,
  }) async {
    final (CredentialModel credentialPreview, String host) =
        await prepareOIDC4VPFlow(keys: keys, uri: uri);
    final trustInfo =
        verifierTrustInfo ?? VerifierTrustInfo(name: host, isTrusted: false);
    if (oidc4vc is Oidc4vciClientFinal) {
      emit(
        state.copyWith(
          qrScanStatus: QrScanStatus.success,
          route: DcqlQueryOfferPickPage.route(
            uri: uri,
            credential: credentialPreview,
            issuer: Issuer.emptyIssuer(host),
            inputDescriptorIndex: 0,
            credentialsToBePresented: [],
            verifierTrustInfo: trustInfo,
          ),
        ),
      );
    } else {
      emit(
        state.copyWith(
          qrScanStatus: QrScanStatus.success,
          route: CredentialManifestOfferPickPage.route(
            uri: uri,
            credential: credentialPreview,
            issuer: Issuer.emptyIssuer(host),
            inputDescriptorIndex: 0,
            credentialsToBePresented: [],
            verifierTrustInfo: trustInfo,
          ),
        ),
      );
    }
  }

  /// Checks the presentation request of [uri] against the profile policy
  /// before the user is asked to consent: a No stops the flow, a Warning goes
  /// to the protocol trace.
  Future<void> enforcePresentationPolicy(Uri uri) async {
    final request = uri.queryParameters['request'];
    final requestUri = uri.queryParameters['request_uri'];
    final requestObject =
        request ??
        (requestUri == null
            ? null
            : await fetchRequestUriPayload(
                url: requestUri,
                client: client,
                oidc4vc: oidc4vc,
                requestUriMethod: uri.queryParameters['request_uri_method'],
              ));
    // A request_uri that could not be fetched is reported by the step that
    // reads the Request Object. Judging the bare query parameters instead
    // would turn a network error into a policy violation.
    if (requestUri != null && request == null && requestObject == '') return;

    final policy = await resolvePolicy(profileCubit.state.model);
    policy.enforce(policy.checkPresentation(uri, requestObject: requestObject));
  }

  /// verify jwt
  Future<void> verifyJWTBeforeLaunchingOIDC4VPANDSIOPV2Flow() async {
    final String? requestUri = state.uri?.queryParameters['request_uri'];
    final String? request = state.uri?.queryParameters['request'];

    final customOidc4vcProfile = profileCubit
        .state
        .model
        .profileSetting
        .selfSovereignIdentityOptions
        .customOidc4vcProfile;
    final isSecurityEnabled = customOidc4vcProfile.securityLevel;

    /// Which generation's rules this request is read under: which
    /// client_id schemes are accepted, whether client_id is required, and
    /// whether the Request Object is verified regardless of the
    /// securityLevel setting.
    final oidc4vp = Oidc4vpClientFactory.create(
      customOidc4vcProfile.oidc4vpDraft,
    );

    late dynamic encodedData;
    if (request != null) {
      encodedData = request;
    } else if (requestUri != null) {
      encodedData = await fetchRequestUriPayload(
        url: requestUri,
        client: client,
        oidc4vc: oidc4vc,
        requestUriMethod: state.uri?.queryParameters['request_uri_method'],
      );
    }

    if (!isSecurityEnabled && !oidc4vp.alwaysVerifiesRequest) {
      emit(state.acceptHost());
      return;
    }

    final Map<String, dynamic> payload = jwtDecode.parseJwt(
      encodedData as String,
    );

    if (oidc4vp.requiresClientId) {
      final rawClientId = payload['client_id'];
      if (rawClientId == null || rawClientId.toString().isEmpty) {
        final error = {
          'error': 'invalid_request',
          'error_description': 'The client_id is missing.',
        };
        unawaited(scanCubit.sendErrorToServer(uri: state.uri!, data: error));
        throw ResponseMessage(data: error);
      }
    }

    var clientId = payload['client_id'].toString();
    //check Signature
    try {
      /// client_id_scheme = did, you need tio use the universal resolver
      ///
      /// client_id_scheme = redirect_uri
      /// (default case if no client_id_scheme)c you need to use the jwks
      ///
      /// client_id_scheme =  x509_san_dns, you need the key from the
      /// certificate
      ///
      /// client_id_scheme = verifier_attestation, the key will be in a
      /// jwt inside teh header
      ///
      /// if client_id starts with "did:" lets consider it is
      /// client_id_scheme n= did, universal resolver
      ///
      /// if client_id starts with http, lets consider it is
      /// client_id_scheme = redirect_uri, fetch jwks

      Map<String, dynamic>? publicKeyJwk;

      var clientIdScheme = payload['client_id_scheme'] as String?;

      /// With OIDC4VP Draft 22 and above the client_id_scheme is removed
      /// from the authorization request but the value is added to the
      /// client_id to be the new client_id value
      ///
      /// in the client_id Authorization Request parameter and other places
      /// where the Client Identifier is used, the Client Identifier Schemes
      /// are prefixed to the usual Client Identifier, separated by a :
      /// (colon) character: <client_id_scheme>:<orig_client_id>

      if (clientIdScheme == null) {
        final clientIdentifier = oidc4vp.readClientIdentifier(clientId);

        if (clientIdentifier == null) {
          final error = {
            'error': 'invalid_request',
            'error_description': oidc4vp.unreadableClientIdentifierDescription,
          };
          unawaited(scanCubit.sendErrorToServer(uri: state.uri!, data: error));
          throw ResponseMessage(data: error);
        }

        clientIdScheme = clientIdentifier.scheme;
        clientId = clientIdentifier.clientId;
      } else if (!oidc4vp.acceptsClientIdScheme(clientIdScheme)) {
        final error = {
          'error': 'invalid_request',
          'error_description': 'Invalid client_id_scheme',
        };
        unawaited(scanCubit.sendErrorToServer(uri: state.uri!, data: error));
        throw ResponseMessage(data: error);
      }

      if (clientIdScheme != null) {
        final Map<String, dynamic> header = jwtDecode.decodeHeader(
          token: encodedData,
        );

        if (clientIdScheme == 'x509_san_dns') {
          publicKeyJwk = await checkX509(
            clientId: clientId,
            encodedData: encodedData,
            header: header,
          );
        } else if (clientIdScheme == 'x509_hash') {
          publicKeyJwk = await checkX509Hash(
            header: header,
            clientId: clientId,
          );
        } else if (clientIdScheme == 'decentralized_identifier' ||
            clientIdScheme == 'did') {
          /// bypass, resolved via universal resolver downstream
        } else if (clientIdScheme == 'verifier_attestation' &&
            oidc4vp.acceptsClientIdScheme(clientIdScheme)) {
          publicKeyJwk = await checkVerifierAttestation(
            clientId: clientId,
            header: header,
            jwtDecode: jwtDecode,
          );
        } else if (clientIdScheme == 'redirect_uri' &&
            oidc4vp.acceptsClientIdScheme(clientIdScheme)) {
          /// no need to verify
          return emit(state.acceptHost());
        } else {
          /// if client_id_scheme is not in the accepted list for the
          /// current draft
          final error = {
            'error': 'invalid_request',
            'error_description': 'Invalid client_id_scheme',
          };
          unawaited(scanCubit.sendErrorToServer(uri: state.uri!, data: error));
          throw ResponseMessage(data: error);
        }

        final VerificationType isVerified = await verifyEncodedData(
          issuer: clientId,
          jwtDecode: jwtDecode,
          jwt: encodedData,
          publicKeyJwk: publicKeyJwk,
          useOAuthAuthorizationServerLink: useOauthServerAuthEndPoint(
            profileCubit.state.model,
          ),
        );

        if (isVerified != VerificationType.verified) {
          return emitError(
            error: ResponseMessage(
              message: ResponseString.RESPONSE_STRING_invalidRequest,
            ),
            callToAction: AiRequestAnalysisButton(link: state.uri.toString()),
          );
        }
      }

      emit(state.acceptHost());
    } catch (e) {
      rethrow;
    }
  }

  /// complete SIOPV2 Flow
  Future<void> completeSiopV2Flow() async {
    try {
      emit(state.loading());
      final redirectUri = state.uri!.queryParameters['redirect_uri'];
      final responseUri = state.uri!.queryParameters['response_uri'];

      final customOidc4vcProfile = profileCubit
          .state
          .model
          .profileSetting
          .selfSovereignIdentityOptions
          .customOidc4vcProfile;

      final clientId = getClientIdForPresentation(
        state.uri!.queryParameters['client_id'],
      );

      final nonce = state.uri?.queryParameters['nonce'];
      final stateValue = state.uri?.queryParameters['state'];

      // final bool? isEBSI =
      //     await isEBSIForVerifier(client: client, uri: state.uri!);

      final didKeyType = customOidc4vcProfile.defaultDid;

      final privateKey = await fetchPrivateKey(
        profileCubit: profileCubit,
        didKeyType: didKeyType,
      );

      final (did, kid) = await fetchDidAndKid(
        privateKey: privateKey,
        profileCubit: profileCubit,
        didKeyType: didKeyType,
      );

      final Map<String, dynamic> responseData = await oidc4vc
          .getDataForSiopV2Flow(
            clientId: clientId.toString(),
            privateKey: privateKey,
            did: did,
            kid: kid,
            redirectUri: redirectUri ?? responseUri!,
            nonce: nonce,
            stateValue: stateValue,
            clientType: customOidc4vcProfile.clientType,
            proofHeader: customOidc4vcProfile.proofHeader,
          );

      if (profileCubit.state.model.isDeveloperMode) {
        final value = await showDataBeforeSending(
          title: 'RESPONSE REQUEST',
          data: responseData,
        );
        if (value) {
          completer = null;
        } else {
          completer = null;
          resetNonceAndAccessTokenAndAuthorizationDetails();
          goBack();
          return;
        }
      }

      final Response<dynamic> response = await oidc4vc.siopv2Flow(
        redirectUri: redirectUri ?? responseUri!,
        dio: client.dio,
        responseData: responseData,
      );

      String? url;

      if (response.headers.map.containsKey('location') &&
          response.headers.map['location'] != null &&
          response.headers.map['location'] is List<dynamic> &&
          (response.headers.map['location']!).isNotEmpty) {
        url = response.headers.map['location']![0];
      }

      if (url != null) {
        final uri = Uri.parse(url);
        if (uri.toString().startsWith(Parameters.redirectUri)) {
          await authorizedFlowStart(uri);
          return;
        }
      }

      emit(
        state.copyWith(
          qrScanStatus: QrScanStatus.success,
          message: StateMessage.success(
            messageHandler: ResponseMessage(
              message: ResponseString.RESPONSE_STRING_authenticationSuccess,
            ),
          ),
        ),
      );
      goBack();
    } catch (e) {
      emitError(error: e);
    }
  }

  Future<void> processSelectedCredentials({
    required List<dynamic> selectedCredentials,
    required String? userPin,
    required String? txCode,
    required Oidc4vcParameters oidc4vcParameters,
  }) async {
    try {
      // The policy is checked before the first request to the authorization
      // server, and decides the whole flow.
      final policy = await resolvePolicy(profileCubit.state.model);
      policy.enforce(policy.checkIssuance(oidc4vcParameters));
      final decisions = policy.decide(oidc4vcParameters);
      final clientAuthentication = policy.clientAuthentication(decisions);

      final customOidc4vcProfile = profileCubit
          .state
          .model
          .profileSetting
          .selfSovereignIdentityOptions
          .customOidc4vcProfile;

      // In the pre-authorized flow with a Wallet Instance Attestation, the
      // token request is the only request that carries the attestation, and
      // addCredentialsInLoop builds that pair — client_id included — right
      // before sending it. Building one here as well would spend an
      // attestation challenge on a proof that is never sent.
      final attestsAtTokenRequest =
          oidc4vcParameters.preAuthorizedCode != null &&
          clientAuthentication == ClientAuthentication.wia;

      final (
        clientId,
        clientSecret,
        authorization,
        oAuthClientAttestation,
        oAuthClientAttestationPop,
      ) = attestsAtTokenRequest
          ? (null, null, null, null, null)
          : await getClientDetails(
              profileCubit: profileCubit,
              isEBSI: oidc4vcParameters.oidc4vcType == OIDC4VCType.EBSI,
              issuer: oidc4vcParameters.issuer,
              authorizationServer: oidc4vcParameters
                  .authorizationServerOpenIdConfiguration
                  .issuer,
              attestationChallengeEndpoint:
                  oidc4vcParameters
                          .authorizationServerOpenIdConfiguration
                          .rawConfiguration?['challenge_endpoint']
                      as String?,
              client: client,
              issuerMetadata:
                  oidc4vcParameters.issuerOpenIdConfiguration.rawConfiguration,
              clientAuthentication: clientAuthentication,
            );

      final publicKeyForDPop = generateP256KeyForDPop();

      if (oidc4vcParameters.preAuthorizedCode != null) {
        /// per OIDC4VCI, when the Authorization Server advertises
        /// `pre-authorized_grant_anonymous_access_supported: true`, the
        /// wallet must omit client_id from the Token Request and skip
        /// client authentication at the Token Endpoint. This must not
        /// apply to the Authorization Code Flow.
        final isAnonymousPreAuthorizedFlow = oidc4vcParameters
            .authorizationServerOpenIdConfiguration
            .preAuthorizedGrantAnonymousAccessSupported;

        await addCredentialsInLoop(
          selectedCredentials: selectedCredentials,
          userPin: userPin,
          txCode: txCode,
          codeForAuthorisedFlow: null,
          codeVerifier: null,
          authorization: isAnonymousPreAuthorizedFlow ? null : authorization,
          clientId: isAnonymousPreAuthorizedFlow ? null : clientId,
          clientSecret: isAnonymousPreAuthorizedFlow ? null : clientSecret,
          oAuthClientAttestation: isAnonymousPreAuthorizedFlow
              ? null
              : oAuthClientAttestation,
          oAuthClientAttestationPop: isAnonymousPreAuthorizedFlow
              ? null
              : oAuthClientAttestationPop,
          publicKeyForDPop: publicKeyForDPop,
          dpop: decisions.dpop,
          clientAuthentication: clientAuthentication,
          oidc4vcParameters: oidc4vcParameters,
        );
      } else {
        emit(state.loading());
        final scope = customOidc4vcProfile.scope;

        final authorizationUri = await getAuthorizationUriForIssuer(
          oidc4vcParameters: oidc4vcParameters,
          selectedCredentials: selectedCredentials,
          scope: scope,
          clientId: clientId,
          clientSecret: clientSecret,
          clientAuthentication: clientAuthentication,
          formatsSupported: customOidc4vcProfile.formatsSupported ?? [],
          oAuthClientAttestation: oAuthClientAttestation,
          oAuthClientAttestationPop: oAuthClientAttestationPop,
          decisions: decisions,
          client: client,
          profileType: profileCubit.state.model.profileType,
          walletIssuer: Parameters.walletIssuer,
          useOAuthAuthorizationServerLink: useOauthServerAuthEndPoint(
            profileCubit.state.model,
          ),
          profileCubit: profileCubit,
          publicKeyForDPop: publicKeyForDPop,
          qrCodeScanCubit: this,
        );

        if (authorizationUri == null) return;

        await LaunchUrl.launchUri(authorizationUri);
        goBack();
      }
    } catch (e) {
      emitError(error: e);
    }
  }

  String? savedNonce;
  String? savedAccessToken;
  List<dynamic>? savedAuthorizationDetails;
  Completer<bool>? completer;

  Future<void> addCredentialsInLoop({
    required Oidc4vcParameters oidc4vcParameters,
    required List<dynamic> selectedCredentials,
    required String? userPin,
    required String? txCode,
    required String? codeForAuthorisedFlow,
    required String? codeVerifier,
    required String? authorization,
    required String? clientId,
    required String? clientSecret,
    required String publicKeyForDPop,
    required bool dpop,
    required ClientAuthentication clientAuthentication,
    String? oAuthClientAttestation,
    String? oAuthClientAttestationPop,
  }) async {
    final allItems = <CredentialAcceptanceItem>[];

    /// How many credentials the issuer deferred: each is a pending card.
    var deferredCount = 0;
    // Replaced by the client_id of the attestation fetched for the token
    // request, which the later credentials of this loop keep using.
    var effectiveClientId = clientId;
    try {
      for (int i = 0; i < selectedCredentials.length; i++) {
        emit(state.loading());

        final customOidc4vcProfile = profileCubit
            .state
            .model
            .profileSetting
            .selfSovereignIdentityOptions
            .customOidc4vcProfile;

        if (oidc4vcParameters.preAuthorizedCode != null ||
            (codeForAuthorisedFlow != null && codeVerifier != null)) {
          /// codeForAuthorisedFlow != null
          /// this is second phase flow for authorization_code
          /// first phase is need for the authentication
          ///
          /// preAuthorizedCode != null
          /// this is full phase flow for preAuthorizedCode

          /// get openid configuration
          Map<String, dynamic>? tokenData;
          if (savedAccessToken == null) {
            var tokenAttestation = oAuthClientAttestation;
            var tokenAttestationPop = oAuthClientAttestationPop;

            /// Wallet Provider Protocol §8: the attestation and its proof of
            /// possession are presented on the Token Request as well as on the
            /// Pushed Authorization Request. A fresh pair is fetched for this
            /// leg rather than replaying the one stored at PAR time, because
            /// the authorization code flow puts a whole browser round trip in
            /// between and a proof of possession is short-lived. The §11 cache
            /// answers from memory, so this costs a signature and, when the
            /// authorization server asks for one, a challenge. In the
            /// pre-authorized flow this is the only attestation fetched: it
            /// also supplies the client_id.
            ///
            /// Skipped when the authorization server grants anonymous
            /// pre-authorized access: that token request carries neither a
            /// client_id nor client authentication (OpenID4VCI).
            final isAnonymousPreAuthorizedFlow =
                oidc4vcParameters.preAuthorizedCode != null &&
                oidc4vcParameters
                    .authorizationServerOpenIdConfiguration
                    .preAuthorizedGrantAnonymousAccessSupported;
            final fetchesClientAttestation =
                clientAuthentication == ClientAuthentication.wia &&
                !isAnonymousPreAuthorizedFlow;
            Future<void> fetchClientAttestation({String? challenge}) async {
              final (
                freshClientId,
                _,
                _,
                freshAttestation,
                freshAttestationPop,
              ) = await getClientDetails(
                profileCubit: profileCubit,
                isEBSI: oidc4vcParameters.oidc4vcType == OIDC4VCType.EBSI,
                issuer: oidc4vcParameters.issuer,
                authorizationServer: oidc4vcParameters
                    .authorizationServerOpenIdConfiguration
                    .issuer,
                attestationChallengeEndpoint:
                    oidc4vcParameters
                            .authorizationServerOpenIdConfiguration
                            .rawConfiguration?['challenge_endpoint']
                        as String?,
                attestationChallenge: challenge,
                client: client,
                issuerMetadata: oidc4vcParameters
                    .issuerOpenIdConfiguration
                    .rawConfiguration,
                clientAuthentication: clientAuthentication,
              );
              effectiveClientId = freshClientId ?? effectiveClientId;
              tokenAttestation = freshAttestation ?? tokenAttestation;
              tokenAttestationPop = freshAttestationPop ?? tokenAttestationPop;
            }

            if (fetchesClientAttestation) await fetchClientAttestation();

            /// get tokendata
            tokenData = oidc4vc.buildTokenData(
              preAuthorizedCode: oidc4vcParameters.preAuthorizedCode,
              userPin: userPin,
              code: codeForAuthorisedFlow,
              codeVerifier: codeVerifier,
              clientId: effectiveClientId,
              txCode: txCode,
              clientSecret: clientSecret,
              authorization: authorization,
              redirectUri: Parameters.redirectUri,
              oAuthClientAttestation: tokenAttestation,
              oAuthClientAttestationPop: tokenAttestationPop,
            );

            if (profileCubit.state.model.isDeveloperMode) {
              final value = await showDataBeforeSending(
                title: 'TOKEN REQUEST',
                data: tokenData,
              );
              if (value) {
                completer = null;
              } else {
                completer = null;
                resetNonceAndAccessTokenAndAuthorizationDetails();
                goBack();
                return;
              }
            }

            String? dPop;

            if (dpop) {
              dPop = await getDPopJwt(
                url: oidc4vcParameters.tokenEndpoint,
                accessToken: savedAccessToken,
                nonce: savedNonce,
                publicKey: publicKeyForDPop,
              );
            }

            /// get token response - retried with fresh proofs when the
            /// authorization server asks for a DPoP nonce (RFC 9449 §8) or for
            /// a fresh attestation challenge (`use_attestation_challenge`),
            /// see `getTokenResponse`.
            final tokenResult = await oidc4vc.getTokenResponse(
              authorization: authorization,
              tokenEndPoint: oidc4vcParameters.tokenEndpoint,
              oAuthClientAttestation: tokenAttestation,
              oAuthClientAttestationPop: tokenAttestationPop,
              dio: client.dio,
              tokenData: tokenData,
              dPop: dPop,
              issuer: oidc4vcParameters.issuer,
              refreshProofs: (answers) async {
                if (fetchesClientAttestation) {
                  await fetchClientAttestation(
                    challenge: answers.attestationChallenge,
                  );
                }
                return (
                  oAuthClientAttestation: tokenAttestation,
                  oAuthClientAttestationPop: tokenAttestationPop,
                  dPop: dPop == null
                      ? null
                      : await getDPopJwt(
                          url: oidc4vcParameters.tokenEndpoint,
                          accessToken: savedAccessToken,
                          nonce: answers.dpopNonce == null ? savedNonce : null,
                          publicKey: publicKeyForDPop,
                          dpopNonce: answers.dpopNonce,
                        ),
                );
              },
            );
            final (
              Map<String, dynamic>? tokenResponse,
              String? accessToken,
              String? cnonce,
              List<dynamic>? authorizationDetails,
            ) = tokenResult;
            savedAccessToken = accessToken;
            savedNonce = cnonce;
            savedAuthorizationDetails = authorizationDetails;

            if (profileCubit.state.model.isDeveloperMode) {
              final formattedData = getFormattedTokenResponse(
                tokenData: tokenResponse,
              );

              final value = await showDataAfterReceiving(formattedData);

              if (value) {
                completer = null;
              } else {
                completer = null;
                resetNonceAndAccessTokenAndAuthorizationDetails();
                goBack();
                return;
              }
            }
          }

          if (savedAccessToken == null) {
            throw ResponseMessage(
              data: {
                'error': 'invalid_request',
                'error_description': 'Access token is not provided.',
              },
            );
          }

          /// get credentials - a credential type we can't fetch (even after
          /// the nonce retry below) is skipped rather than blocking the
          /// others
          (List<dynamic>?, String?, String?, List<List<String>>)? result;
          try {
            try {
              result = await getCredential(
                credential: selectedCredentials[i],
                cryptoHolderBinding: customOidc4vcProfile.cryptoHolderBinding,
                didKeyType: customOidc4vcProfile.defaultDid,
                clientId: effectiveClientId,
                profileCubit: profileCubit,
                accessToken: savedAccessToken!,
                cnonce: savedNonce,
                authorizationDetails: savedAuthorizationDetails,
                qrCodeScanCubit: this,
                publicKeyForDPop: publicKeyForDPop,
                dpop: dpop,
                clientAuthentication: clientAuthentication,
                oidc4vcParameters: oidc4vcParameters,
              );
            } catch (e) {
              if (e is DioException &&
                  e.response != null &&
                  e.response!.data is Map<String, dynamic> &&
                  (e.response!.data as Map<String, dynamic>).containsKey(
                    'c_nonce',
                  )) {
                final nonce = e.response!.data['c_nonce'].toString();
                savedNonce = nonce;
                result = await getCredential(
                  credential: selectedCredentials[i],
                  cryptoHolderBinding: customOidc4vcProfile.cryptoHolderBinding,
                  didKeyType: customOidc4vcProfile.defaultDid,
                  clientId: effectiveClientId,
                  profileCubit: profileCubit,
                  accessToken: savedAccessToken!,
                  cnonce: nonce,
                  authorizationDetails: savedAuthorizationDetails,
                  qrCodeScanCubit: this,
                  publicKeyForDPop: publicKeyForDPop,
                  dpop: dpop,
                  clientAuthentication: clientAuthentication,
                  oidc4vcParameters: oidc4vcParameters,
                );
              } else {
                rethrow;
              }
            }
          } catch (e) {
            log.e('Failed to fetch credential ${selectedCredentials[i]}: $e');
            continue;
          }

          if (result == null) continue;

          final (
            encodedCredentialOrFutureTokens,
            deferredCredentialEndpoint,
            format,
            credentialKeyIds,
          ) = result;

          final lastElement = encodedCredentialOrFutureTokens!.last;

          /// update nonce value
          if (lastElement is Map<String, dynamic>) {
            if (lastElement.containsKey('c_nonce')) {
              savedNonce = lastElement['c_nonce'].toString();
            }
          }

          if (profileCubit.state.model.isDeveloperMode) {
            final formattedData = getFormattedCredentialResponse(
              credentialData: encodedCredentialOrFutureTokens,
            );

            final value = await showDataAfterReceiving(formattedData);

            if (value) {
              completer = null;
            } else {
              completer = null;
              resetNonceAndAccessTokenAndAuthorizationDetails();
              goBack();
              return;
            }
          }

          /// build credentials - accumulated, not inserted yet
          final items = await addCredentialData(
            scannedResponse: state.uri.toString(),
            accessToken: savedAccessToken!,
            credentialsCubit: credentialsCubit,
            secureStorageProvider: getSecureStorage,
            credential: selectedCredentials[i],
            issuer: oidc4vcParameters.issuer,
            jwtDecode: jwtDecode,
            deferredCredentialEndpoint: deferredCredentialEndpoint,
            encodedCredentialOrFutureTokens: encodedCredentialOrFutureTokens,
            format: format!,
            qrCodeScanCubit: this,
            openIdConfiguration: oidc4vcParameters.issuerOpenIdConfiguration,
            credentialKeyIds: credentialKeyIds,
            dpopKey: dpop ? publicKeyForDPop : null,
          );
          allItems.addAll(items);
          deferredCount += encodedCredentialOrFutureTokens
              .where(
                (token) => isDeferredCredentialResponse(
                  token,
                  deferredCredentialEndpoint,
                ),
              )
              .length;
        } else {
          throw ResponseMessage(
            data: {
              'error': 'invalid_format',
              'error_description':
                  'Some issue with pre-authorization or '
                  'authorization flow parameters.',
            },
          );
        }
      }

      resetNonceAndAccessTokenAndAuthorizationDetails();

      if (allItems.isEmpty && deferredCount > 0) {
        // Nothing to accept now: the pending cards are stored and collected
        // when the issuer is ready.
        emit(
          state.copyWith(
            qrScanStatus: QrScanStatus.idle,
            message: StateMessage.info(
              messageHandler: ResponseMessage(
                message: ResponseString
                    .RESPONSE_STRING_theIssuanceOfThisCredentialIsPending,
              ),
            ),
          ),
        );
        return;
      }

      if (allItems.isEmpty) {
        emitError(
          error: ResponseMessage(
            data: {
              'error': 'invalid_request',
              'error_description': 'No credential could be retrieved.',
            },
          ),
        );
        return;
      }

      final languageCode = profileCubit.langCubit.state.locale.languageCode;
      final fallbackHost =
          Uri.tryParse(oidc4vcParameters.issuer)?.host ??
          oidc4vcParameters.issuer;

      final issuerDisplay = resolveIssuerDisplay(
        issuerOpenIdConfiguration: oidc4vcParameters.issuerOpenIdConfiguration,
        locale: languageCode,
        fallbackHost: fallbackHost,
      );

      // Reuse the value already computed in oidc4vciAcceptHost when it's
      // available, rather than repeating the trusted-list certificate
      // check. Falls back to computing it here for flows that never went
      // through that cache (e.g. resuming authorization_code after the
      // browser redirect).
      final trustedList = profileCubit.state.model.trustedList;
      final trustedListEnabled = profileCubit
          .state
          .model
          .profileSetting
          .walletSecurityOptions
          .trustedList;
      final isIssuerTrusted =
          oidc4vcParameters.isIssuerTrusted ??
          () {
            if (!trustedListEnabled || trustedList == null) return false;
            return oidc4vc.findTrustedIssuer(
                  trustedList: trustedList,
                  issuerOpenIdConfiguration:
                      oidc4vcParameters.issuerOpenIdConfiguration,
                  vcTypes: oidc4vc.offeredVcTypes(oidc4vcParameters),
                ) !=
                null;
          }();
      // A vc+jwt names its issuer's certificate chain itself, which can
      // establish the trust the issuer's metadata does not.
      final isTrusted =
          isIssuerTrusted ||
          (trustedListEnabled &&
              trustedList != null &&
              areVcJwtIssuersTrusted(
                credentials: [
                  for (final item in allItems) ...item.credentialModels,
                ],
                trustedList: trustedList,
                vcTypes: oidc4vc.offeredVcTypes(oidc4vcParameters),
              ));

      navigateToOidc4vcCredentialPickPage(
        items: allItems,
        issuerName: issuerDisplay.name,
        issuerLogoUri: issuerDisplay.logoUri,
        isTrusted: isTrusted,
        uri: Uri.parse(oidc4vcParameters.issuer),
        oidc4vcParameters: oidc4vcParameters,
      );
    } catch (e) {
      resetNonceAndAccessTokenAndAuthorizationDetails();
      emitError(error: e);
    }
  }

  Future<bool> showDataBeforeSending({
    String? title,
    Map<String, dynamic>? data,
    String? fullData,
  }) async {
    completer = Completer<bool>();

    var formattedData = '';

    if (fullData != null) {
      formattedData = fullData;
    } else {
      formattedData =
          '''
<b>$title :</b> 
${const JsonEncoder.withIndent('  ').convert(data)}
''';

      /// jwt
      final jwtMappedIterable = JsonPath(r'$..jwt').read(data);

      if (jwtMappedIterable.isNotEmpty) {
        final jwtValue = jwtMappedIterable.first.value;

        if (jwtValue != null) {
          final jwt = jwtValue.toString();

          try {
            final header = jwtDecode.parseJwtHeader(jwt);
            final payload = jwtDecode.parseJwt(jwt);

            final jwtData =
                '''
<b>HEADER :</b>
${const JsonEncoder.withIndent('  ').convert(header)}\n
<b>PAYLOAD :</b>
${const JsonEncoder.withIndent('  ').convert(payload)}
''';
            formattedData = '$formattedData\n$jwtData';
          } catch (e) {
            //
          }
        }
      }

      /// id_token
      final idTokenMappedIterable = JsonPath(r'$..id_token').read(data);

      if (idTokenMappedIterable.isNotEmpty) {
        final jwtValue = idTokenMappedIterable.first.value;

        if (jwtValue != null) {
          final jwt = jwtValue.toString();

          try {
            final header = jwtDecode.parseJwtHeader(jwt);
            final payload = jwtDecode.parseJwt(jwt);

            final jwtData =
                '''
<b>HEADER :</b> 
${const JsonEncoder.withIndent('  ').convert(header)}\n
<b>PAYLOAD :</b> 
${const JsonEncoder.withIndent('  ').convert(payload)}
''';
            formattedData = '$formattedData\n$jwtData';
          } catch (e) {
            //
          }
        }
      }
    }

    emit(
      state.copyWith(
        qrScanStatus: QrScanStatus.pauseForDisplay,
        dialogData: formattedData,
      ),
    );

    final value = await completer!.future;

    return value;
  }

  Future<bool> showDataAfterReceiving(String formattedData) async {
    completer = Completer<bool>();

    emit(
      state.copyWith(
        qrScanStatus: QrScanStatus.pauseForDialog,
        dialogData: formattedData,
      ),
    );

    final value = await completer!.future;

    return value;
  }

  void resetNonceAndAccessTokenAndAuthorizationDetails() {
    savedAccessToken = null;
    savedNonce = null;
    savedAuthorizationDetails = null;
  }

  void goBack() {
    emit(state.copyWith(qrScanStatus: QrScanStatus.goBack));
  }

  void clearRoute() {
    emit(state.copyWith(qrScanStatus: QrScanStatus.idle, route: null));
  }

  Future<void> authorizedFlowStart(Uri uri) async {
    emit(
      state.copyWith(uri: uri, qrScanStatus: QrScanStatus.authorizationFlow),
    );
  }

  /// Exchanges the code of an authorization response for the credentials
  /// selected before the browser round trip.
  ///
  /// [authorizationResponseIssuer] is the response's `iss` parameter (RFC
  /// 9207), null when it has none.
  Future<void> authorizedFlowCompletion({
    required Map<String, dynamic> statePayload,
    required String codeForAuthorisedFlow,
    required String? authorizationResponseIssuer,
    required QRCodeScanCubit qrCodeScanCubit,
  }) async {
    try {
      final containsAllRequiredKey = statePayload.containsKey('challenge');
      if (!containsAllRequiredKey) {
        throw ResponseMessage(
          data: {
            'error': 'invalid_request',
            'error_description': 'The state value is incorrect.',
          },
        );
      }

      if (profileCubit.state.model.isDeveloperMode) {
        final formattedData =
            '''
<b>AUTHORIZATION RESPONSE:</b>
${state.uri}
''';

        final value = await qrCodeScanCubit.showDataBeforeSending(
          fullData: formattedData,
        );

        if (value) {
          qrCodeScanCubit.completer = null;
        } else {
          qrCodeScanCubit.completer = null;
          qrCodeScanCubit.resetNonceAndAccessTokenAndAuthorizationDetails();
          qrCodeScanCubit.goBack();
          return;
        }
      }
      final oidc4VCIState = profileCubit.getOidc4VCIState(
        statePayload['challenge'] as String,
      );
      final String oidc4vciDraft = oidc4VCIState!.oidc4vciDraft;

      final OIDC4VCIDraftType? oidc4vciDraftType = OIDC4VCIDraftType.values
          .firstWhereOrNull((ele) => ele.numbering == oidc4vciDraft);

      if (oidc4vciDraftType == null) {
        throw Exception();
      }

      // RFC 9207 §2.4: a response that may come from another authorization
      // server than the one the request went to (a mix-up attack) is refused
      // before its code, or anything else, goes to any endpoint.
      final expectedIssuer = oidc4VCIState.authorizationServer;
      final issuerError = checkAuthorizationResponseIssuer(
        iss: authorizationResponseIssuer,
        expectedIssuer: expectedIssuer,
        issRequired: oidc4VCIState.authorizationResponseIss,
      );
      if (issuerError != null) {
        throw ResponseMessage(
          message: ResponseString.RESPONSE_STRING_issuerNotVerified,
          data: {
            'error_description': switch (issuerError) {
              AuthorizationResponseIssuerError.mismatch =>
                'The authorization response names the issuer '
                    '$authorizationResponseIssuer, but the request was sent '
                    'to ${expectedIssuer ?? 'a server with no known issuer'}.',
              AuthorizationResponseIssuerError.missing =>
                'The authorization response has no iss parameter, which '
                    'this authorization server must send (RFC 9207).',
            },
          },
        );
      }

      final issuerOpenIdConfiguration = await oidc4vc.getIssuerMetaData(
        baseUrl: oidc4VCIState.issuer,
        dio: client.dio,
      );

      await addCredentialsInLoop(
        selectedCredentials: oidc4VCIState.selectedCredentials,
        userPin: null,
        txCode: null,
        codeForAuthorisedFlow: codeForAuthorisedFlow,
        codeVerifier: oidc4VCIState.codeVerifier,
        authorization: oidc4VCIState.authorization,
        clientId: oidc4VCIState.clientId,
        clientSecret: oidc4VCIState.clientSecret,
        oAuthClientAttestation: oidc4VCIState.oAuthClientAttestation,
        oAuthClientAttestationPop: oidc4VCIState.oAuthClientAttestationPop,
        publicKeyForDPop: oidc4VCIState.publicKeyForDPo,
        dpop: oidc4VCIState.dpop,
        clientAuthentication: oidc4VCIState.resumedClientAuthentication(
          profileCubit
              .state
              .model
              .profileSetting
              .selfSovereignIdentityOptions
              .customOidc4vcProfile,
        ),
        oidc4vcParameters: Oidc4vcParameters(
          oidc4vciDraftType: oidc4vciDraftType,
          useOAuthAuthorizationServerLink: false,
          initialUri: Uri(),
          userPinRequired: false,
          issuerState: null,
          issuer: oidc4VCIState.issuer,
          oidc4vcType: oidc4VCIState.isEBSI ? OIDC4VCType.EBSI : null,
          tokenEndpoint: oidc4VCIState.tokenEndpoint,
          issuerOpenIdConfiguration: issuerOpenIdConfiguration,
          authorizationServerOpenIdConfiguration: oidc4VCIState
              .resumedAuthorizationServerConfiguration(),
        ),
      );
      await profileCubit.deleteOidc4VCIState(oidc4VCIState.challenge);
    } catch (e) {
      emitError(error: e);
    }
  }

  /// check the validity of the request and prepare for OIDC4VP flow
  /// Refuses an OpenID4VP 1.0 request whose `transaction_data` the wallet
  /// cannot show or bind to the credentials its DCQL query asks for, before
  /// the user is asked anything (OpenID4VP 1.0 §8.4).
  @visibleForTesting
  void checkTransactionData({
    required Uri uri,
    required Map<String, dynamic> requestObject,
  }) {
    final dcqlQuery = requestObject['dcql_query'];
    final credentialQueries = dcqlQuery is Map<String, dynamic>
        ? dcqlQuery['credentials']
        : null;
    try {
      Parameters.transactionHandlers.dataTypes.parse(
        requestObject['transaction_data'],
        credentialQueryIds: {
          if (credentialQueries is List)
            for (final query in credentialQueries)
              if (query is Map<String, dynamic> && query['id'] is String)
                query['id'] as String,
        },
      );
    } on TransactionDataException catch (e) {
      unawaited(scanCubit.sendErrorToServer(uri: uri, data: e.toJson()));
      throw ResponseMessage(data: e.toJson());
    }
  }

  Future<(CredentialModel credentialPreview, String host)> prepareOIDC4VPFlow({
    required List<String> keys,
    required Uri uri,
  }) async {
    if (oidc4vc is Oidc4vciClientFinal) {
      final requestUri = uri.queryParameters['request_uri'];
      if (requestUri == null) {
        throw Exception('REQUEST_URI_NOT_PRESENT_IN_URI');
      }
      // The Request Object fetched when the request was scanned.
      final dcqlQuery = await fetchRequestUriPayload(
        url: requestUri,
        client: client,
        oidc4vc: oidc4vc,
        requestUriMethod: uri.queryParameters['request_uri_method'],
      );
      if (dcqlQuery is! String || dcqlQuery.isEmpty) {
        throw Exception('ERROR_FETCHING_DCQL_QUERY');
      }
      checkTransactionData(
        uri: uri,
        requestObject: jwtDecode.decodePayload(token: dcqlQuery),
      );
      final CredentialModel credentialPreview = CredentialModel(
        id: 'id',
        image: 'image',
        credentialPreview: Credential.dummy(),
        shareLink: 'shareLink',
        data: const {},
        jwt: dcqlQuery,
        profileLinkedId: profileCubit.state.model.profileType.getVCId,
      );

      final host = await getHost(uri: uri, client: client, oidc4vc: oidc4vc);

      return (credentialPreview, host);
    } else if (!keys.contains('presentation_definition') &&
        !keys.contains('presentation_definition_uri')) {
      final error = {
        'error': 'invalid_request',
        'error_description':
            'The presentation_definition or presentation_definition_uri is '
            'required, only one but one is required.',
      };
      unawaited(scanCubit.sendErrorToServer(uri: uri, data: error));
      throw ResponseMessage(data: error);
    }

    final Map<String, dynamic>? presentationDefinitionData =
        await getPresentationDefinition(client: client, uri: uri);

    if (presentationDefinitionData == null) {
      final error = {
        'error': 'invalid_request',
        'error_description': 'Presentation definition is invalid',
      };
      unawaited(scanCubit.sendErrorToServer(uri: uri, data: error));
      throw ResponseMessage(data: error);
    }

    final PresentationDefinition presentationDefinition =
        PresentationDefinition.fromJson(presentationDefinitionData);

    if (presentationDefinition.inputDescriptors.isEmpty) {
      final error = {
        'error': 'invalid_request',
        'error_description':
            'The input_descriptors is required in the presentation_definition'
            ' object',
      };
      unawaited(scanCubit.sendErrorToServer(uri: uri, data: error));
      throw ResponseMessage(data: error);
    }

    if (presentationDefinition.inputDescriptors.isEmpty) {
      final error = {
        'error': 'invalid_request',
        'error_description':
            'The input_descriptors is required in the presentation_definition'
            ' object',
      };
      unawaited(scanCubit.sendErrorToServer(uri: uri, data: error));
      throw ResponseMessage(data: error);
    }

    Map<String, dynamic>? clientMetaData;

    if (presentationDefinition.format == null) {
      clientMetaData = await getClientMetada(client: client, uri: uri);

      if (clientMetaData != null) {
        if (!clientMetaData.containsKey('vp_formats')) {
          final error = {
            'error': 'invalid_request',
            'error_description': 'Format is missing.',
          };
          unawaited(scanCubit.sendErrorToServer(uri: uri, data: error));
          throw ResponseMessage(data: error);
        }
      }
    }

    for (final descriptor in presentationDefinition.inputDescriptors) {
      if (descriptor.constraints == null) {
        final error = {
          'error': 'invalid_request',
          'error_description': 'Presentation definition is invalid',
        };
        unawaited(scanCubit.sendErrorToServer(uri: uri, data: error));
        throw ResponseMessage(data: error);
      }
    }

    final CredentialManifest credentialManifest = CredentialManifest(
      'id',
      IssuedBy('', ''),
      null,
      presentationDefinition,
    );

    final CredentialModel credentialPreview = CredentialModel(
      id: 'id',
      image: 'image',
      credentialPreview: Credential.dummy(),
      shareLink: 'shareLink',
      data: const {},
      jwt: null,
      credentialManifest: credentialManifest,
      profileLinkedId: profileCubit.state.model.profileType.getVCId,
    );

    final host = await getHost(uri: uri, client: client, oidc4vc: oidc4vc);

    return (credentialPreview, host);
  }
}
