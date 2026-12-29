import 'package:altme/app/app.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/dashboard/home/tab_bar/credentials/detail/helper_functions/verify_credential.dart';
import 'package:altme/oidc4vc/helper_function/verify_encoded_data.dart';
import 'package:dio/dio.dart';
import 'package:http/http.dart' as http;
import 'package:jwt_decode/jwt_decode.dart';
import 'package:oidc4vc/oidc4vc.dart';
import 'package:vc_data_model/vc_data_model.dart';

/// The validity of [item]: its expiry first, then its status list and its
/// signature. When the status cannot be fetched (offline, server down) it is
/// [CredentialStatus.unknown]. The security level setting does not apply
/// here: it only gates presentations.
///
/// [dio] serves the status list and key lookups that do not go through
/// [client]; a new [Dio] is used when omitted. [httpClient] serves the
/// status lists of a `vc+jwt` (VCDM 2.0 secured with JOSE).
Future<CredentialStatus> credentialValidity({
  required CredentialModel item,
  required ProfileModel profileModel,
  required VcService vcService,
  required DioClient client,
  required JWTDecode jwtDecode,
  Dio? dio,
  http.Client? httpClient,
}) async {
  try {
    return await _CredentialValidity(
      item: item,
      profileModel: profileModel,
      vcService: vcService,
      client: client,
      jwtDecode: jwtDecode,
      dio: dio ?? Dio(),
      httpClient: httpClient,
    ).check();
  } on NetworkException {
    return CredentialStatus.unknown;
  } on DioException {
    return CredentialStatus.unknown;
  } catch (_) {
    return CredentialStatus.invalidStatus;
  }
}

class _CredentialValidity {
  _CredentialValidity({
    required this.item,
    required this.profileModel,
    required this.vcService,
    required this.client,
    required this.jwtDecode,
    required this.dio,
    this.httpClient,
  });

  final CredentialModel item;
  final ProfileModel profileModel;
  final VcService vcService;
  final DioClient client;
  final JWTDecode jwtDecode;
  final Dio dio;
  final http.Client? httpClient;

  CustomOidc4VcProfile get _customOidc4vcProfile => profileModel
      .profileSetting
      .selfSovereignIdentityOptions
      .customOidc4vcProfile;

  bool get _useOAuthAuthorizationServerLink =>
      useOauthServerAuthEndPoint(profileModel);

  Future<CredentialStatus> check() async {
    final expirationDate = item.expirationDate;
    if (expirationDate != null &&
        !UiDate.parseExpirationDate(expirationDate).isAfter(DateTime.now())) {
      return CredentialStatus.expired;
    }

    if (item.getFormat == VCFormatType.vcJwt.vcValue) return _vcJwt();

    /// if credential has no status there is no point in verifying it
    if (item.data['status'] == null) return CredentialStatus.noStatus;

    if (item.credentialPreview.credentialSubjectModel.credentialSubjectType ==
        CredentialSubjectType.walletCredential) {
      return CredentialStatus.active;
    }

    final tokenStatus = await _tokenStatusList();
    if (tokenStatus != null) return tokenStatus;

    final credentialStatus = item.credentialPreview.credentialStatus;
    if (credentialStatus is Map<String, dynamic>) {
      final status = await _statusListCredential(credentialStatus);
      if (status != null) return status;
    }
    if (credentialStatus is List<dynamic>) {
      for (final iteratedData in credentialStatus) {
        if (iteratedData is Map<String, dynamic>) {
          final status = await _statusListCredential(iteratedData);
          if (status != null) return status;
        }
      }
    }

    final jwt = item.jwt;
    if (jwt != null) return _jwtSignature(jwt);

    if (item.credentialPreview.credentialStatus != null) {
      final revocationStatus = await item.checkRevocationStatus();
      if (revocationStatus != CredentialStatus.active) {
        return CredentialStatus.invalidStatus;
      }
    }
    return _proofOfPurpose();
  }

  /// The token status list (`status.status_list`) of an SD-JWT or JWT
  /// credential: null when it has none or is not revoked.
  Future<CredentialStatus?> _tokenStatusList() async {
    final status = item.data['status'];
    if (status is! Map<String, dynamic>) return null;
    final statusList = status['status_list'];
    if (statusList is! Map<String, dynamic>) return null;
    return _tokenStatus(statusList);
  }

  /// The IETF Token Status List entry [statusList] (`uri` and `idx`): null
  /// when it is incomplete or the credential is not revoked.
  Future<CredentialStatus?> _tokenStatus(
    Map<String, dynamic> statusList,
  ) async {
    final statusListUri = statusList['uri']?.toString();
    final statusListIndex = int.tryParse(statusList['idx'].toString());
    if (statusListUri == null || statusListIndex == null) return null;

    final response = await client.get(
      statusListUri,
      headers: {
        'Content-Type': 'application/json; charset=UTF-8',
        'accept': 'application/statuslist+jwt',
      },
      isCachingEnabled: _customOidc4vcProfile.statusListCache,
      options: Options().copyWith(
        sendTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 10),
      ),
    );

    final payload = jwtDecode.parseJwt(response.toString());

    final isVerified = await verifyStatusListToken(
      statusListToken: response.toString(),
      issuer: payload['iss']?.toString() ?? item.issuer,
      jwtDecode: jwtDecode,
      referencedTokenKey: item.jwt == null
          ? null
          : x5cLeafKey(jwt: item.jwt!, jwtDecode: jwtDecode),
      isCachingEnabled: _customOidc4vcProfile.statusListCache,
      useOAuthAuthorizationServerLink: _useOAuthAuthorizationServerLink,
      dio: dio,
    );

    if (isVerified != VerificationType.verified) {
      return CredentialStatus.statusListInvalidSignature;
    }

    final newStatusList = payload['status_list'];
    if (newStatusList is Map<String, dynamic>) {
      final lst = newStatusList['lst'].toString();
      final bits = int.tryParse(newStatusList['bits'].toString()) ?? 1;
      if (tokenStatusListStatus(index: statusListIndex, lst: lst, bits: bits) !=
          0) {
        // revoked
        return CredentialStatus.invalidStatus;
      }
    }
    return null;
  }

  /// A `credentialStatus` entry of a W3C credential: null when not revoked.
  Future<CredentialStatus?> _statusListCredential(
    Map<String, dynamic> credentialStatus,
  ) async {
    final data = CredentialStatusField.fromJson(credentialStatus);

    // TODO(hawkbee): Using Dio directly is solving the issue but
    /// it probably means an issue.
    /// in the parameters of DioClient
    /// Status invalid of an emailpass in a jwt_vc_json format #3283
    final response = await dio.get<String>(
      data.statusListCredential,
      options: Options(
        headers: {'Content-Type': 'application/json; charset=UTF-8'},
        sendTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 10),
      ),
    );

    final payload = jwtDecode.parseJwt(response.toString());

    // verify the signature of the VC with the kid of the JWT
    final isVerified = await verifyEncodedData(
      issuer: payload['iss']?.toString() ?? item.issuer,
      jwtDecode: jwtDecode,
      jwt: response.toString(),
      fromStatusList: true,
      isCachingEnabled: _customOidc4vcProfile.statusListCache,
      useOAuthAuthorizationServerLink: _useOAuthAuthorizationServerLink,
      dio: dio,
    );

    if (isVerified != VerificationType.verified) {
      return CredentialStatus.statusListInvalidSignature;
    }

    final vc = payload['vc'];
    if (vc is! Map<String, dynamic>) return null;
    final credentialSubject = vc['credentialSubject'];
    if (credentialSubject is! Map<String, dynamic>) return null;
    final encodedList = credentialSubject['encodedList'];
    if (encodedList is! String) return null;

    final statusListIndex = int.tryParse(data.statusListIndex);
    if (statusListIndex == null) {
      throw Exception('statusListIndex is not a numeric value');
    }
    if (bitstringStatusListBit(
          index: statusListIndex,
          encodedList: encodedList,
        ) !=
        0) {
      // revoked
      return CredentialStatus.invalidStatus;
    }
    return null;
  }

  Future<CredentialStatus> _jwtSignature(String jwt) async {
    final header = jwtDecode.decodeHeader(token: jwt);

    Map<String, dynamic>? publicKeyJwk;

    final x5c = header['x5c'];
    if (x5c != null && x5c is List) {
      // clientId = '' because the iss which was used is not mandatory
      publicKeyJwk = await checkX509(
        encodedData: jwt,
        header: header,
        clientId: '',
      );
    }

    final isVerified = await verifyEncodedData(
      issuer: item.issuer,
      jwtDecode: jwtDecode,
      jwt: jwt,
      publicKeyJwk: publicKeyJwk,
      useOAuthAuthorizationServerLink: _useOAuthAuthorizationServerLink,
      isSdJwtVc:
          item.getFormat == VCFormatType.vcSdJWT.vcValue ||
          item.getFormat == VCFormatType.dcSdJWT.vcValue,
      dio: dio,
    );

    return isVerified == VerificationType.verified
        ? CredentialStatus.active
        : CredentialStatus.invalidSignature;
  }

  /// A VCDM 2.0 credential secured with JOSE: its signature, its VCDM 2.0
  /// form (and, in the High Assurance profile, ETSI TS 119 472-1 clause 7)
  /// and its validity dates, then its `credentialStatus`: a
  /// `TokenStatusList` entry through the IETF Token Status List check of
  /// SD-JWT VC, the W3C status lists through `vc_data_model`.
  Future<CredentialStatus> _vcJwt() async {
    final jwt = item.jwt;
    if (jwt == null) return CredentialStatus.invalidSignature;

    final result = await Oidc4vciClientFactory.create(OIDC4VCIDraftType.final1)
        .verifyJoseCredential(
          vcJwt: jwt,
          isCachingEnabled: _customOidc4vcProfile.statusListCache,
          dio: dio,
          useOAuthAuthorizationServerLink: _useOAuthAuthorizationServerLink,
          profile: profileModel.profileType == ProfileType.EUDIW
              ? EaaProfile.etsi472
              : EaaProfile.none,
          checkStatus: false,
        );
    final errors = result.verification.errors;
    if (errors.isNotEmpty) {
      return errors.any((error) => error.startsWith('Expired'))
          ? CredentialStatus.expired
          : CredentialStatus.invalidSignature;
    }

    final status = result.credential['credentialStatus'];
    if (status == null) return CredentialStatus.noStatus;
    final entries = (status is List ? status : [status])
        .whereType<Map<String, dynamic>>();
    for (final entry in entries) {
      if (entry['type'] != 'TokenStatusList') continue;
      final tokenStatus = await _tokenStatus(entry);
      if (tokenStatus != null) return tokenStatus;
    }

    final listStatus = await JoseVcVerifier(
      httpClient: httpClient,
    ).checkStatus(result.credential);
    if (listStatus.isRevoked || listStatus.errors.contains(_suspendedError)) {
      return CredentialStatus.invalidStatus;
    }
    // The list could not be read or verified: the status is not known.
    if (listStatus.errors.isNotEmpty) return CredentialStatus.unknown;
    return CredentialStatus.active;
  }

  /// `vc_data_model`'s error for a status list entry of purpose suspension
  /// whose bit is set.
  static const _suspendedError = 'Credential is suspended.';

  Future<CredentialStatus> _proofOfPurpose() async {
    if (item.data.isEmpty) return CredentialStatus.pending;

    final result = await vcService.verifyCredential(item.data);

    if (result.warnings.isNotEmpty) return CredentialStatus.active;
    if (result.errors.isNotEmpty) return CredentialStatus.invalidStatus;
    return CredentialStatus.active;
  }
}
