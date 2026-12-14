import 'dart:async';
import 'dart:convert';

import 'package:altme/app/app.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/dashboard/profile/models/display_external_issuer.dart';
import 'package:altme/dashboard/profile/profile_provider/get_profile_from_provider.dart';
import 'package:altme/dashboard/profile/profile_provider/get_wallet_attestation_data.dart';
import 'package:altme/lang/cubit/lang_cubit.dart';
import 'package:altme/oidc4vc/helper_function/credential_key_alias.dart';
import 'package:altme/oidc4vc/model/oidc4vci_stack.dart';
import 'package:altme/oidc4vc/model/oidc4vci_state.dart';
import 'package:bloc/bloc.dart';
import 'package:did_kit/did_kit.dart';
import 'package:dio/dio.dart';
import 'package:equatable/equatable.dart';
import 'package:http/http.dart' as http;
import 'package:json_annotation/json_annotation.dart';
import 'package:jwt_decode/jwt_decode.dart';
import 'package:oidc4vc/oidc4vc.dart';
import 'package:platform_p256_keys/platform_p256_keys.dart';
import 'package:random_string/random_string.dart';

import 'package:secure_storage/secure_storage.dart';
import 'package:trusted_list/trusted_list.dart';

part 'profile_cubit.g.dart';

part 'profile_state.dart';

class ProfileCubit extends Cubit<ProfileState> {
  ProfileCubit({
    required this.secureStorageProvider,
    required this.oidc4vc,
    required this.didKitProvider,
    required this.langCubit,
    required this.jwtDecode,
    this.walletAttestationProvider,
    this.credentialKeySigner,
    this.platformKeys = const PlatformP256Keys(),
    HighAssuranceConfigurationLoader? highAssuranceConfigurationLoader,
  }) : super(ProfileState(model: ProfileModel.empty())) {
    _loadHighAssuranceConfiguration =
        highAssuranceConfigurationLoader ?? _fetchHighAssuranceConfiguration;
    _loading = load();
  }

  final SecureStorageProvider secureStorageProvider;
  OIDC4VCIClient oidc4vc;
  final DIDKitProvider didKitProvider;
  final LangCubit langCubit;
  final JWTDecode jwtDecode;

  /// The wallet provider's client attestation scheme, when this wallet has one
  /// that outlives a single request.
  ///
  /// The OpenID4VCI call sites reach their attestation through here rather than
  /// building one themselves, because a scheme that keeps per-issuer state -
  /// the Wallet Provider Protocol caches an attestation per credential issuer
  /// (§11) and spends each key attestation once (§12.11) - cannot be rebuilt
  /// per call without losing that state. Left `null`, every call site falls
  /// back to a request-scoped provider chosen by its client authentication
  /// (see `getClientDetails`).
  final WalletAttestationProvider? walletAttestationProvider;

  /// Resolves a signer for a credential-binding key by its local handle, for
  /// a credential issued with a Wallet Key Attestation (Wallet Provider
  /// Protocol §12) rather than the wallet's own proof-of-possession key.
  ///
  /// Left `null`, a credential never carries a [CredentialModel.keyId] either
  /// (there is nothing to resolve), so every call site keeps presenting with
  /// the wallet's usual key exactly as before.
  final JwtSigner Function(String keyId)? credentialKeySigner;

  /// The platform key store, which holds the keys of mso_mdoc credentials
  /// and of batch copies.
  final PlatformP256Keys platformKeys;

  /// The signer of the credential-binding key [keyId], or `null` when this
  /// wallet has none for it.
  ///
  /// The key of an mso_mdoc or of a batch copy is in the platform key store;
  /// any other [keyId] is a Wallet Key Attestation key, which
  /// [credentialKeySigner] signs with.
  JwtSigner? signerForCredentialKey(String keyId) => isPlatformKeyAlias(keyId)
      ? (header, payload) => platformKeys.signCompactJws(
          alias: keyId,
          header: header,
          payload: payload,
        )
      : credentialKeySigner?.call(keyId);

  /// Fetches a fresh Wallet Instance Attestation, then the High Assurance
  /// configuration it unlocks (see [refreshHighAssuranceProfile]).
  late final HighAssuranceConfigurationLoader _loadHighAssuranceConfiguration;

  /// The refresh under way, shared by every caller until it ends.
  Future<bool>? _highAssuranceRefresh;

  /// The load of the stored profile started with the cubit.
  late final Future<void> _loading;

  /// Whether [load] read the stored profile: until then the model is a
  /// placeholder.
  bool _profileLoaded = false;

  Timer? _timer;

  int loginAttemptCount = 0;

  void passcodeEntered() {
    loginAttemptCount++;
    if (loginAttemptCount > 3) return;

    if (loginAttemptCount == 3) {
      setActionAllowValue(value: false);
      _timer = Timer.periodic(const Duration(minutes: 1), (timer) {
        resetloginAttemptCount();
        _timer?.cancel();
      });
    }
  }

  void resetloginAttemptCount() {
    loginAttemptCount = 0;
    setActionAllowValue(value: true);
  }

  void setActionAllowValue({required bool value}) {
    emit(state.copyWith(status: AppStatus.idle, allowLogin: value));
  }

  Future<void> load() async {
    final ssiKey = await secureStorageProvider.get(SecureStorageKeys.ssiKey);

    if (ssiKey == null) {
      return emit(state.copyWith(status: AppStatus.success));
    }

    emit(state.loading());

    final log = getLogger('ProfileCubit - load');
    try {
      var walletProtectionType = WalletProtectionType.pinCode;

      final walletProtectionTypeString = await secureStorageProvider.get(
        SecureStorageKeys.walletProtectionType,
      );

      if (walletProtectionTypeString != null) {
        final enumVal = WalletProtectionType.values.firstWhereOrNull(
          (ele) => ele.toString() == walletProtectionTypeString,
        );
        if (enumVal != null) {
          walletProtectionType = enumVal;
        }
      }

      /// developer mode

      final isDeveloperModeValue = await secureStorageProvider.get(
        SecureStorageKeys.isDeveloperMode,
      );

      bool isDeveloperMode =
          isDeveloperModeValue != null && isDeveloperModeValue == 'true';

      /// profileType

      var profileType = ProfileType.defaultOne;

      final profileTypeString = await secureStorageProvider.get(
        SecureStorageKeys.profileType,
      );

      if (profileTypeString != null) {
        final enumVal = ProfileType.values.firstWhereOrNull(
          (ele) => ele.toString() == profileTypeString,
        );
        if (enumVal != null) {
          profileType = enumVal;
        }
      }
      final oidc4VCIStackJsonString = await secureStorageProvider.get(
        SecureStorageKeys.oidc4VCIStack,
      );
      late Oidc4VCIStack oidc4VCIStack;
      if (oidc4VCIStackJsonString == null) {
        oidc4VCIStack = Oidc4VCIStack();
      } else {
        oidc4VCIStack = Oidc4VCIStack.fromJson(
          json.decode(oidc4VCIStackJsonString) as Map<String, dynamic>,
        );
      }

      String? enterpriseWalletName;

      final enterpriseProfileSettingJsonString = await secureStorageProvider
          .get(SecureStorageKeys.enterpriseProfileSetting);

      if (enterpriseProfileSettingJsonString != null) {
        final ProfileSetting enterpriseProfileSetting = ProfileSetting.fromJson(
          json.decode(enterpriseProfileSettingJsonString)
              as Map<String, dynamic>,
        );

        enterpriseWalletName =
            enterpriseProfileSetting.generalOptions.profileName;
      }

      /// profileSetting
      late ProfileSetting profileSetting;

      late ProfileModel profileModel;

      /// based on profileType set the profile setting
      switch (profileType) {
        case ProfileType.custom:
          final customProfileSettingJsonString = await secureStorageProvider
              .get(SecureStorageKeys.customProfileSettings);

          if (customProfileSettingJsonString != null) {
            final customProfileSettingMap =
                jsonDecode(customProfileSettingJsonString)
                    as Map<String, dynamic>;

            profileSetting = ProfileSetting.fromJson(customProfileSettingMap);
          } else {
            profileSetting = ProfileSetting.initial();
          }

          profileModel = ProfileModel(
            walletProtectionType: walletProtectionType,
            isDeveloperMode: isDeveloperMode,
            profileType: profileType,
            profileSetting: profileSetting,
            enterpriseWalletName: enterpriseWalletName,
          );

        case ProfileType.defaultOne:
          final privateKey = await getPrivateKey(
            didKeyType: Parameters.didKeyTypeForDefault,
            profileCubit: this,
          );

          final (did, _) = await getDidAndKid(
            didKeyType: Parameters.didKeyTypeForDefault,
            privateKey: privateKey,
            profileCubit: this,
          );

          profileModel = ProfileModel.defaultOne(
            walletProtectionType: walletProtectionType,
            isDeveloperMode: isDeveloperMode,
            clientId: did,
            clientSecret: randomString(12),
            enterpriseWalletName: enterpriseWalletName,
          );

        case ProfileType.diipv5:
          final privateKey = await getPrivateKey(
            didKeyType: Parameters.didKeyTypeForOwfBaselineProfile,
            profileCubit: this,
          );

          final (did, _) = await getDidAndKid(
            didKeyType: Parameters.didKeyTypeForOwfBaselineProfile,
            privateKey: privateKey,
            profileCubit: this,
          );

          profileModel = ProfileModel.diipv5(
            walletProtectionType: walletProtectionType,
            isDeveloperMode: isDeveloperMode,
            clientId: did,
            clientSecret: randomString(12),
            enterpriseWalletName: enterpriseWalletName,
          );

        case ProfileType.enterprise:
          if (enterpriseProfileSettingJsonString != null) {
            profileSetting = ProfileSetting.fromJson(
              json.decode(enterpriseProfileSettingJsonString)
                  as Map<String, dynamic>,
            );
            if (profileSetting.settingsMenu.displayDeveloperMode == false) {
              isDeveloperMode = false;
            }
          } else {
            profileSetting = ProfileSetting.initial();
          }

          profileModel = ProfileModel(
            walletProtectionType: walletProtectionType,
            isDeveloperMode: isDeveloperMode,
            profileType: profileType,
            profileSetting: profileSetting,
            enterpriseWalletName: profileSetting.generalOptions.profileName,
          );
        case ProfileType.EUDIW:
          profileSetting = await _storedHighAssuranceSetting();

          profileModel = ProfileModel(
            walletProtectionType: walletProtectionType,
            isDeveloperMode: isDeveloperMode,
            profileType: profileType,
            profileSetting: profileSetting,
            enterpriseWalletName: enterpriseWalletName,
          );
      }

      // TrustedList logic
      if (profileModel.profileSetting.walletSecurityOptions.trustedList) {
        final trustedListUrl =
            profileModel.profileSetting.walletSecurityOptions.trustedListUrl;
        final heldList = profileModel.trustedList;
        final needsUpdate = heldList == null || !_downloadedToday(heldList);
        if (trustedListUrl != null &&
            trustedListUrl.isNotEmpty &&
            needsUpdate) {
          // Offline, the wallet opens with the list it already has.
          try {
            profileModel = await addTrustedList(trustedListUrl, profileModel);
          } catch (e, s) {
            log.e('trusted list not updated', error: e, stackTrace: s);
          }
        }
      }
      profileModel = profileModel.copyWith(oidc4VCIStack: oidc4VCIStack);

      await update(profileModel);
      _profileLoaded = true;
    } catch (e, s) {
      log.e('something went wrong', error: e, stackTrace: s);
      emit(
        state.error(
          messageHandler: ResponseMessage(
            message: ResponseString.RESPONSE_STRING_FAILED_TO_LOAD_PROFILE,
          ),
        ),
      );
    }
  }

  Future<ProfileModel> addTrustedList(
    String trustedListUrl,
    ProfileModel profileModel,
  ) async {
    try {
      final response = await http.get(Uri.parse(trustedListUrl));
      if (response.statusCode == 200) {
        final trustedList = TrustedList.fromJson(
          jsonDecode(response.body) as Map<String, dynamic>,
        );
        final updatedTrustedList = TrustedList(
          ecosystem: trustedList.ecosystem,
          lastUpdated: trustedList.lastUpdated,
          entities: trustedList.entities,
          uploadDateTime: DateTime.now(),
        );
        final newProfileModel = profileModel.copyWith(
          trustedList: updatedTrustedList,
        );
        return newProfileModel;
      } else {
        throw Exception(
          'Failed to download trusted list: ${response.statusCode}',
        );
      }
    } catch (e) {
      throw Exception('Failed to fetch trusted list: $e');
    }
  }

  Future<void> update(ProfileModel profileModel, {AppStatus? status}) async {
    emit(state.loading());
    final log = getLogger('ProfileCubit - update');

    try {
      await secureStorageProvider.set(
        SecureStorageKeys.oidc4VCIStack,
        jsonEncode(profileModel.oidc4VCIStack),
      );

      await secureStorageProvider.set(
        SecureStorageKeys.walletProtectionType,
        profileModel.walletProtectionType.toString(),
      );

      await secureStorageProvider.set(
        SecureStorageKeys.isDeveloperMode,
        profileModel.isDeveloperMode.toString(),
      );

      await secureStorageProvider.set(
        SecureStorageKeys.profileType,
        profileModel.profileType.toString(),
      );
      oidc4vc = Oidc4vciClientFactory.create(
        profileModel
            .profileSetting
            .selfSovereignIdentityOptions
            .customOidc4vcProfile
            .oidc4vciDraft,
      );
      emit(
        state.copyWith(
          model: profileModel,
          status: status ?? AppStatus.success,
        ),
      );
    } catch (e, s) {
      log.e('something went wrong', error: e, stackTrace: s);

      emit(
        state.error(
          messageHandler: ResponseMessage(
            message: ResponseString.RESPONSE_STRING_FAILED_TO_SAVE_PROFILE,
          ),
        ),
      );
    }
  }

  Future<void> setWalletProtectionType({
    required WalletProtectionType walletProtectionType,
  }) async {
    final profileModel = state.model.copyWith(
      walletProtectionType: walletProtectionType,
    );
    await update(profileModel);
  }

  Future<void> updateProfileSetting({
    DidKeyType? didKeyType,
    bool? securityLevel,
    bool? scope,
    bool? cryptoHolderBinding,
    bool? credentialManifestSupport,
    ClientAuthentication? clientAuthentication,
    String? clientId,
    String? clientSecret,
    bool? confirmSecurityVerifierAccess,
    bool? secureSecurityAuthenticationWithPinCode,
    bool? trustedList,
    bool? verifySecurityIssuerWebsiteIdentity,
    OIDC4VCIDraftType? oidc4vciDraftType,
    OIDC4VPDraftType? oidc4vpDraftType,
    ClientType? clientType,
    VCFormatType? vcFormatType,
    List<VCFormatType>? formatsSupported,
    ProofHeaderType? proofHeaderType,
    ProofType? proofType,
    bool? pushAuthorizationRequest,
    bool? statusListCaching,
    bool? displayNotification,
    bool? dpopSupport,
    bool? displayMode,
    bool? proximityPeripheralServer,
    bool? proximityCentralClient,
  }) async {
    late TrustedList? trustedListContent;
    if (trustedList != null) {
      if (trustedList) {
        final trustedListUrl =
            state.model.profileSetting.walletSecurityOptions.trustedListUrl;
        if (trustedListUrl == null || trustedListUrl.isEmpty) {
          throw Exception(
            'Trusted list URL is not set in the profile settings.',
          );
        }
        trustedListContent = (await addTrustedList(
          trustedListUrl,
          state.model,
        )).trustedList;
      } else {
        trustedListContent = null;
      }
    } else {
      trustedListContent = null;
    }
    final profileModel = state.model.copyWith(
      trustedList: trustedListContent,
      profileSetting: state.model.profileSetting.copyWith(
        walletSecurityOptions: state.model.profileSetting.walletSecurityOptions
            .copyWith(
              confirmSecurityVerifierAccess: confirmSecurityVerifierAccess,
              verifySecurityIssuerWebsiteIdentity:
                  verifySecurityIssuerWebsiteIdentity,
              secureSecurityAuthenticationWithPinCode:
                  secureSecurityAuthenticationWithPinCode,
              trustedList: trustedList,
            ),
        helpCenterOptions: state.model.profileSetting.helpCenterOptions
            .copyWith(displayNotification: displayNotification),
        selfSovereignIdentityOptions: state
            .model
            .profileSetting
            .selfSovereignIdentityOptions
            .copyWith(
              proximityPeripheralServer: proximityPeripheralServer,
              proximityCentralClient: proximityCentralClient,
              customOidc4vcProfile: state
                  .model
                  .profileSetting
                  .selfSovereignIdentityOptions
                  .customOidc4vcProfile
                  .copyWith(
                    defaultDid: didKeyType,
                    securityLevel: securityLevel,
                    proofHeader: proofHeaderType,
                    scope: scope,
                    cryptoHolderBinding: cryptoHolderBinding,
                    credentialManifestSupport: credentialManifestSupport,
                    clientAuthentication: clientAuthentication,
                    clientId: clientId,
                    clientSecret: clientSecret,
                    oidc4vciDraft: oidc4vciDraftType,
                    oidc4vpDraft: oidc4vpDraftType,
                    clientType: clientType,
                    vcFormatType: vcFormatType,
                    proofType: proofType,
                    pushAuthorizationRequest: pushAuthorizationRequest,
                    statusListCache: statusListCaching,
                    dpopSupport: dpopSupport,
                    formatsSupported: formatsSupported,
                    displayMode: displayMode,
                  ),
            ),
      ),
    );

    await secureStorageProvider.set(
      SecureStorageKeys.customProfileSettings,
      jsonEncode(profileModel.profileSetting.toJson()),
    );

    emit(state.copyWith(model: profileModel, status: AppStatus.success));
  }

  Future<void> setDeveloperModeStatus({bool enabled = false}) async {
    final profileModel = state.model.copyWith(isDeveloperMode: enabled);
    await update(profileModel);
  }

  Future<void> setProfileSetting({
    required ProfileSetting profileSetting,
    required ProfileType profileType,
  }) async {
    final externalIssuers =
        profileSetting.discoverCardsOptions?.displayExternalIssuer;

    final updatedExternalIssuer = <DisplayExternalIssuer>[];
    if (externalIssuers != null) {
      for (final data in externalIssuers) {
        // background image
        String? backgroundImage = data.background_url;
        if (backgroundImage != null && isURL(backgroundImage)) {
          try {
            final http.Response response = await http.get(
              Uri.parse(backgroundImage),
            );
            if (response.statusCode == 200) {
              backgroundImage = base64Encode(response.bodyBytes);
            }
          } catch (e) {
            //
          }
        }

        // logo
        String? logo = data.logo;
        if (logo != null && isURL(logo)) {
          try {
            final http.Response response = await http.get(Uri.parse(logo));
            if (response.statusCode == 200) {
              logo = base64Encode(response.bodyBytes);
            }
          } catch (e) {
            //
          }
        }

        //created update external issuer
        final issuer = data.copyWith(
          background_url: backgroundImage,
          logo: logo,
        );
        updatedExternalIssuer.add(issuer);
      }
    }

    String? companyLogo = profileSetting.generalOptions.companyLogo;

    ///company logo

    if (isURL(companyLogo)) {
      try {
        final http.Response response = await http.get(Uri.parse(companyLogo));
        if (response.statusCode == 200) {
          companyLogo = base64Encode(response.bodyBytes);
        }
      } catch (e) {
        //
      }
    }

    String? companyLogoLight = profileSetting.generalOptions.companyLogoLight;

    ///company Logo Light

    if (companyLogoLight != null && isURL(companyLogoLight)) {
      try {
        final http.Response response = await http.get(
          Uri.parse(companyLogoLight),
        );
        if (response.statusCode == 200) {
          companyLogoLight = base64Encode(response.bodyBytes);
        }
      } catch (e) {
        //
      }
    }
    late TrustedList? trustedListContent;
    final hasTrustedList = profileSetting.walletSecurityOptions.trustedList;
    if (hasTrustedList) {
      final trustedListUrl =
          state.model.profileSetting.walletSecurityOptions.trustedListUrl;
      if (trustedListUrl == null || trustedListUrl.isEmpty) {
        throw Exception('Trusted list URL is not set in the profile settings.');
      }
      final trustedList = await addTrustedList(trustedListUrl, state.model);
      trustedListContent = trustedList.trustedList;
    } else {
      trustedListContent = null;
    }

    final profileModel = state.model.copyWith(
      isDeveloperMode:
          profileSetting.settingsMenu.displayDeveloperMode &&
          state.model.isDeveloperMode,
      profileSetting: profileSetting.copyWith(
        generalOptions: profileSetting.generalOptions.copyWith(
          companyLogo: companyLogo,
          companyLogoLight: companyLogoLight,
        ),
        discoverCardsOptions: profileSetting.discoverCardsOptions?.copyWith(
          displayExternalIssuer: updatedExternalIssuer,
        ),
      ),
      profileType: profileType,
      // Any other profile keeps the name of the enterprise profile installed,
      // if there is one.
      enterpriseWalletName: profileType == ProfileType.enterprise
          ? profileSetting.generalOptions.profileName
          : null,
      trustedList: trustedListContent,
    );
    await update(profileModel);
  }

  @override
  Future<void> close() async {
    _timer?.cancel();
    final closeFuture = super.close();
    return closeFuture;
  }

  Future<void> setProfile(ProfileType profileType, {AppStatus? status}) async {
    final previousProfileType = state.model.profileType;
    if (previousProfileType == ProfileType.custom) {
      await secureStorageProvider.set(
        SecureStorageKeys.customProfileSettings,
        jsonEncode(state.model.profileSetting.toJson()),
      );
    }

    switch (profileType) {
      case ProfileType.defaultOne:
        await update(
          ProfileModel.defaultOne(
            walletProtectionType: state.model.walletProtectionType,
            isDeveloperMode: state.model.isDeveloperMode,
            enterpriseWalletName: state.model.enterpriseWalletName,
            clientId: state
                .model
                .profileSetting
                .selfSovereignIdentityOptions
                .customOidc4vcProfile
                .clientId,
            clientSecret: state
                .model
                .profileSetting
                .selfSovereignIdentityOptions
                .customOidc4vcProfile
                .clientSecret,
          ),
          status: status,
        );

      case ProfileType.diipv5:
        await update(
          ProfileModel.diipv5(
            walletProtectionType: state.model.walletProtectionType,
            isDeveloperMode: state.model.isDeveloperMode,
            enterpriseWalletName: state.model.enterpriseWalletName,
            clientId: state
                .model
                .profileSetting
                .selfSovereignIdentityOptions
                .customOidc4vcProfile
                .clientId,
            clientSecret: state
                .model
                .profileSetting
                .selfSovereignIdentityOptions
                .customOidc4vcProfile
                .clientSecret,
          ),
          status: status,
        );
      case ProfileType.custom:
        final String? customProfileSettingBackup = await secureStorageProvider
            .get(SecureStorageKeys.customProfileSettings);

        late ProfileSetting customProfileSetting;

        if (customProfileSettingBackup == null) {
          customProfileSetting = ProfileSetting.initial();
        } else {
          final profileJson =
              json.decode(customProfileSettingBackup) as Map<String, dynamic>;

          customProfileSetting = ProfileSetting.fromJson(profileJson);
        }

        await update(
          state.model.copyWith(
            profileType: profileType,
            profileSetting: customProfileSetting,
          ),
          status: status,
        );
      case ProfileType.enterprise:
        final String enterpriseProfileSettingData =
            await secureStorageProvider.get(
              SecureStorageKeys.enterpriseProfileSetting,
            ) ??
            jsonEncode(state.model.profileSetting);
        final enterpriseProfileSetting = ProfileSetting.fromJson(
          json.decode(enterpriseProfileSettingData) as Map<String, dynamic>,
        );

        await update(
          state.model.copyWith(
            isDeveloperMode:
                enterpriseProfileSetting.settingsMenu.displayDeveloperMode &&
                state.model.isDeveloperMode,
            profileType: profileType,
            profileSetting: enterpriseProfileSetting,
            enterpriseWalletName:
                enterpriseProfileSetting.generalOptions.profileName,
          ),
          status: status,
        );
      case ProfileType.EUDIW:
        // Works offline: the wallet provider's configuration comes with
        // [refreshHighAssuranceProfile].
        await update(
          state.model.copyWith(
            profileType: profileType,
            profileSetting: await _storedHighAssuranceSetting(),
          ),
          status: status,
        );
        // In the background: switching profile must not wait on the network.
        // A list held from another profile is not the High Assurance one.
        unawaited(
          _loadHighAssuranceTrustedList(
            force: previousProfileType != ProfileType.EUDIW,
          ),
        );
    }
  }

  /// The High Assurance configuration last received from the wallet provider,
  /// or the hard-coded one when none was received yet.
  Future<ProfileSetting> _storedHighAssuranceSetting() async {
    final stored = await secureStorageProvider.get(
      SecureStorageKeys.europeanWalletProfileSetting,
    );
    if (stored == null) return ProfileSetting.highAssurance();
    return ProfileSetting.fromJson(jsonDecode(stored) as Map<String, dynamic>);
  }

  /// Puts the wallet on the High Assurance profile, then refreshes that
  /// profile's configuration from the wallet provider without waiting for it.
  /// Called at each cold start (#3605).
  ///
  /// Every wallet but an enterprise one runs on High Assurance: a wallet still
  /// on another profile (Default, DIIP, Custom: installed before High
  /// Assurance became the default) is moved to it. An enterprise wallet keeps
  /// the configuration its organisation gave it. Nothing is decided before the
  /// stored profile is loaded: the placeholder model would move an enterprise
  /// wallet too.
  Future<void> ensureHighAssuranceProfile() async {
    await _loading;
    if (!_profileLoaded || isClosed) return;
    final profileType = state.model.profileType;
    if (profileType == ProfileType.enterprise) return;
    if (profileType != ProfileType.EUDIW) {
      await setProfile(ProfileType.EUDIW);
    }
    unawaited(refreshHighAssuranceProfile());
  }

  /// Asks the wallet provider for a Wallet Instance Attestation, then for the
  /// High Assurance configuration (the provider serves it only against a
  /// fresh attestation).
  ///
  /// On success the configuration is stored, applied when the wallet is on
  /// the High Assurance profile and differs from the one in use, and the
  /// wallet credential is added. On failure the current configuration stays;
  /// unless [reportFailure] is false, an error is emitted when the wallet has
  /// no attestation at all.
  ///
  /// Overlapping calls share one attempt. Returns whether it succeeded.
  Future<bool> refreshHighAssuranceProfile({bool reportFailure = true}) {
    final refresh = _highAssuranceRefresh ??= _refreshHighAssuranceProfile()
        .whenComplete(() => _highAssuranceRefresh = null);
    if (!reportFailure) return refresh;
    return refresh.then((succeeded) async {
      if (!succeeded &&
          !isClosed &&
          await secureStorageProvider.get(
                SecureStorageKeys.walletAttestationData,
              ) ==
              null) {
        emit(
          state.error(
            messageHandler: ResponseMessage(
              message:
                  ResponseString.RESPONSE_STRING_walletAttestationUnavailable,
            ),
          ),
        );
      }
      return succeeded;
    });
  }

  Future<bool> _refreshHighAssuranceProfile() async {
    late ProfileSetting profileSetting;
    try {
      profileSetting = ProfileSetting.fromJson(
        await _loadHighAssuranceConfiguration(),
      );
      await secureStorageProvider.set(
        SecureStorageKeys.europeanWalletProfileSetting,
        jsonEncode(profileSetting.toJson()),
      );
    } catch (e, s) {
      getLogger(
        'ProfileCubit - refreshHighAssuranceProfile',
      ).e('High Assurance configuration not received', error: e, stackTrace: s);
      return false;
    }
    if (isClosed) return true;
    if (state.model.profileType == ProfileType.EUDIW) {
      final previousTrustedListUrl =
          state.model.profileSetting.walletSecurityOptions.trustedListUrl;
      if (profileSetting != state.model.profileSetting) {
        await update(state.model.copyWith(profileSetting: profileSetting));
      }
      await _loadHighAssuranceTrustedList(
        force:
            profileSetting.walletSecurityOptions.trustedListUrl !=
            previousTrustedListUrl,
      );
      emit(state.copyWith(status: AppStatus.addEuropeanProfile));
    }
    return true;
  }

  /// Downloads the trusted list the High Assurance configuration names, when
  /// it asks for one (#3607): the mdoc reader checks the issuer's root
  /// certificate against it, and the OIDC4VP flow the verifier.
  ///
  /// Unless [force]d, a list downloaded today is kept. Offline, the wallet
  /// keeps the list it has. The list is stored only if the wallet is still on
  /// the High Assurance profile once it arrives.
  Future<void> _loadHighAssuranceTrustedList({required bool force}) async {
    final options = state.model.profileSetting.walletSecurityOptions;
    final url = options.trustedListUrl;
    if (!options.trustedList || url == null || url.isEmpty) return;
    final held = state.model.trustedList;
    if (!force && held != null && _downloadedToday(held)) return;
    try {
      final downloaded = (await addTrustedList(url, state.model)).trustedList;
      if (isClosed || state.model.profileType != ProfileType.EUDIW) return;
      await update(state.model.copyWith(trustedList: downloaded));
    } catch (e, s) {
      getLogger(
        'ProfileCubit - trusted list',
      ).e('High Assurance trusted list not updated', error: e, stackTrace: s);
    }
  }

  bool _downloadedToday(TrustedList trustedList) {
    final uploaded = trustedList.uploadDateTime;
    final today = DateTime.now();
    return uploaded != null &&
        uploaded.year == today.year &&
        uploaded.month == today.month &&
        uploaded.day == today.day;
  }

  Future<void> resetProfile() async {
    final profileModel = ProfileModel.empty();
    await update(profileModel);
  }

  void addOidc4VCI(Oidc4VCIState data) {
    final list = List<Oidc4VCIState>.from(state.model.oidc4VCIStack!.stack);
    final stackLength = list.length;
    if (stackLength > 4) {
      list.removeAt(0);
    }
    list.add(data);
    update(state.model.copyWith(oidc4VCIStack: Oidc4VCIStack(stack: list)));
  }

  Oidc4VCIState? getOidc4VCIStateFromJWT(String? key) {
    if (key == null) {
      return null;
    }
    final jwt = JWTDecode().decodePayload(token: key);
    final challenge = jwt['challenge'] as String;
    final oidc4VCIState = getOidc4VCIState(challenge);
    return oidc4VCIState;
  }

  Oidc4VCIState? getOidc4VCIState(String? key) {
    if (key == null) {
      return null;
    }
    final candidates = state.model.oidc4VCIStack!.stack
        .where((element) => element.challenge == key)
        .toList();
    return candidates[0];
  }

  Future<void> deleteOidc4VCIState(String? key) async {
    if (key == null) {
      final completedFuture = Future<void>.value();
      return completedFuture;
    }

    final Oidc4VCIStack oidc4VCIStack = state.model.oidc4VCIStack!;
    oidc4VCIStack.stack.removeWhere((element) => element.challenge == key);
    final profilModel = state.model.copyWith(oidc4VCIStack: oidc4VCIStack);
    await update(profilModel);
    final completedFuture = Future<void>.value();
    return completedFuture;
  }

  /// Fetches a Wallet Instance Attestation from the wallet provider (stored
  /// on the way), then the High Assurance configuration it unlocks.
  Future<Map<String, dynamic>> _fetchHighAssuranceConfiguration() async {
    const url = 'https://wallet-provider.com';
    final client = DioClient(
      secureStorageProvider: secureStorageProvider,
      dio: Dio(),
    );
    final walletAttestationData = await getWalletAttestationData(
      url: url,
      secureStorageProvider: secureStorageProvider,
      profileModel: state.model,
      client: client,
      jwtDecode: JWTDecode(),
    );
    final profileSettingJson = await getProfileFromProvider(
      email: 'eudiw|guest@eudiw.local',
      password: 'guest-password',
      jwtVc: walletAttestationData,
      url: url,
      client: client,
    );
    return json.decode(profileSettingJson) as Map<String, dynamic>;
  }
}

/// Fetches the High Assurance configuration from the wallet provider.
typedef HighAssuranceConfigurationLoader =
    Future<Map<String, dynamic>> Function();
