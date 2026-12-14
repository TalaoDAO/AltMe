import 'dart:convert';
import 'dart:io';

import 'package:altme/app/app.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/dashboard/home/tab_bar/credentials/detail/helper_functions/credential_validity.dart';
import 'package:did_kit/did_kit.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http_mock_adapter/http_mock_adapter.dart';
import 'package:jose_plus/jose.dart';
import 'package:jwt_decode/jwt_decode.dart';
import 'package:mocktail/mocktail.dart';
import 'package:secure_storage/secure_storage.dart';

class _MockDioClient extends Mock implements DioClient {}

class _MockDIDKitProvider extends Mock implements DIDKitProvider {}

const _issuer = 'https://status.example.com/statuslist';
const _statusListUri = '$_issuer/1';
const _statusListKid = 'status-list-key';

/// The Greek demo PID (`dc+sd-jwt`) of the Pixel 6, without its JWT, with
/// the given [status] claim and [expirationDate].
CredentialModel _credential({
  Map<String, dynamic>? status,
  DateTime? expirationDate,
}) {
  final json =
      jsonDecode(
            File(
              'test/dashboard/home/tab_bar/credentials/detail/view/fixtures/'
              'pid_sd_jwt_with_portrait.json',
            ).readAsStringSync(),
          )
          as Map<String, dynamic>;
  json['jwt'] = null;
  json['expirationDate'] = expirationDate == null
      ? null
      : '${expirationDate.millisecondsSinceEpoch ~/ 1000}';
  final data = json['data'] as Map<String, dynamic>;
  if (status != null) data['status'] = status;
  return CredentialModel.fromJson(json);
}

Map<String, dynamic> _statusClaim({int idx = 0}) => {
  'status_list': {'idx': idx, 'uri': _statusListUri},
};

/// A status list where every credential is [revoked] or none is.
String _statusListToken(JsonWebKey key, {required bool revoked}) {
  final lst = base64Url
      .encode(GZipCodec().encode([if (revoked) 0xff else 0x00]))
      .replaceAll('=', '');
  final builder = JsonWebSignatureBuilder()
    ..jsonContent = {
      'iss': _issuer,
      'sub': _statusListUri,
      'iat': 1792169054,
      'status_list': {'bits': 1, 'lst': lst},
    }
    ..setProtectedHeader('typ', 'statuslist+jwt')
    ..setProtectedHeader('kid', _statusListKid)
    ..addRecipient(key, algorithm: 'ES256');
  return builder.build().toCompactSerialization();
}

void main() {
  // Key discovery clears a cache entry in secure storage first.
  TestWidgetsFlutterBinding.ensureInitialized();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
        (_) async => null,
      );
  setUpAll(() {
    initSecureStorage;
    registerFallbackValue(Options());
  });

  late JsonWebKey statusListKey;
  late Dio dio;
  late _MockDioClient client;
  late _MockDIDKitProvider didKitProvider;
  late ProfileModel profileModel;

  setUp(() {
    statusListKey = JsonWebKey.generate('ES256');
    dio = Dio();
    DioAdapter(dio: dio, matcher: const UrlRequestMatcher())
      ..onGet(
        'https://status.example.com/.well-known/oauth-authorization-server/statuslist',
        (server) =>
            server.reply(200, {'issuer': _issuer, 'jwks_uri': '$_issuer/jwks'}),
      )
      ..onGet(
        '$_issuer/jwks',
        (server) => server.reply(200, {
          'keys': [
            {
              ...Map<String, dynamic>.from(statusListKey.toJson())..remove('d'),
              'kid': _statusListKid,
            },
          ],
        }),
      );
    client = _MockDioClient();
    didKitProvider = _MockDIDKitProvider();
    when(
      () => didKitProvider.verifyCredential(any(), any()),
    ).thenAnswer((_) async => '{"warnings": [], "errors": []}');
    // The security level is off: it must not stop the validity check.
    profileModel = ProfileModel.empty();
  });

  void serveStatusList({required bool revoked}) {
    when(
      () => client.get(
        _statusListUri,
        headers: any(named: 'headers'),
        isCachingEnabled: any(named: 'isCachingEnabled'),
        options: any(named: 'options'),
      ),
    ).thenAnswer(
      (_) async => _statusListToken(statusListKey, revoked: revoked),
    );
  }

  Future<CredentialStatus> validity(CredentialModel item) => credentialValidity(
    item: item,
    profileModel: profileModel,
    didKitProvider: didKitProvider,
    client: client,
    jwtDecode: JWTDecode(),
    dio: dio,
  );

  group('credentialValidity', () {
    test('the security level is off in these tests', () {
      expect(
        profileModel
            .profileSetting
            .selfSovereignIdentityOptions
            .customOidc4vcProfile
            .securityLevel,
        isFalse,
      );
    });

    test('is expired past its expiry date, without a status', () async {
      final status = await validity(
        _credential(
          expirationDate: DateTime.now().subtract(const Duration(days: 1)),
        ),
      );

      expect(status, CredentialStatus.expired);
      verifyNever(
        () => client.get(
          any(),
          headers: any(named: 'headers'),
          isCachingEnabled: any(named: 'isCachingEnabled'),
          options: any(named: 'options'),
        ),
      );
    });

    test('is expired before its status list is fetched', () async {
      serveStatusList(revoked: false);

      final status = await validity(
        _credential(
          status: _statusClaim(),
          expirationDate: DateTime.now().subtract(const Duration(days: 1)),
        ),
      );

      expect(status, CredentialStatus.expired);
    });

    test('has no status when not expired and without a status', () async {
      final status = await validity(
        _credential(
          expirationDate: DateTime.now().add(const Duration(days: 30)),
        ),
      );

      expect(status, CredentialStatus.noStatus);
    });

    test('is invalid when revoked in its status list', () async {
      serveStatusList(revoked: true);

      final status = await validity(
        _credential(
          status: _statusClaim(idx: 3),
          expirationDate: DateTime.now().add(const Duration(days: 30)),
        ),
      );

      expect(status, CredentialStatus.invalidStatus);
    });

    test('is active when not revoked in its status list', () async {
      serveStatusList(revoked: false);

      final status = await validity(
        _credential(
          status: _statusClaim(idx: 3),
          expirationDate: DateTime.now().add(const Duration(days: 30)),
        ),
      );

      expect(status, CredentialStatus.active);
    });

    test('is unknown when the status list cannot be fetched', () async {
      when(
        () => client.get(
          _statusListUri,
          headers: any(named: 'headers'),
          isCachingEnabled: any(named: 'isCachingEnabled'),
          options: any(named: 'options'),
        ),
      ).thenThrow(
        NetworkException(
          message: NetworkError.NETWORK_ERROR_NO_INTERNET_CONNECTION,
        ),
      );

      final status = await validity(_credential(status: _statusClaim()));

      expect(status, CredentialStatus.unknown);
    });

    test('is invalid when the status list is not signed by its '
        'issuer', () async {
      when(
        () => client.get(
          _statusListUri,
          headers: any(named: 'headers'),
          isCachingEnabled: any(named: 'isCachingEnabled'),
          options: any(named: 'options'),
        ),
      ).thenAnswer(
        (_) async =>
            _statusListToken(JsonWebKey.generate('ES256'), revoked: false),
      );

      final status = await validity(_credential(status: _statusClaim()));

      expect(status, CredentialStatus.statusListInvalidSignature);
    });
  });
}
