import 'dart:convert';

import 'package:altme/app/app.dart';
import 'package:altme/connection_bridge/connection_bridge.dart';
import 'package:altme/credentials/credentials.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/deep_link/deep_link.dart';
import 'package:altme/enterprise/cubit/enterprise_cubit.dart';
import 'package:altme/query_by_example/query_by_example.dart';
import 'package:altme/scan/scan.dart';
import 'package:altme/wallet/cubit/wallet_cubit.dart';
import 'package:beacon_flutter/beacon_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jwt_decode/jwt_decode.dart';
import 'package:mocktail/mocktail.dart';
import 'package:oidc4vc/oidc4vc.dart';
import 'package:secure_storage/secure_storage.dart';

class _MockDioClient extends Mock implements DioClient {}

class _MockScanCubit extends Mock implements ScanCubit {}

class _MockProfileCubit extends Mock implements ProfileCubit {}

class _MockCredentialsCubit extends Mock implements CredentialsCubit {}

class _MockQueryByExampleCubit extends Mock implements QueryByExampleCubit {}

class _MockDeepLinkCubit extends Mock implements DeepLinkCubit {}

class _MockBeacon extends Mock implements Beacon {}

class _MockWalletConnectCubit extends Mock implements WalletConnectCubit {}

class _MockSecureStorage extends Mock implements SecureStorageProvider {}

class _MockOIDC4VCIClient extends Mock implements OIDC4VCIClient {}

class _MockWalletCubit extends Mock implements WalletCubit {}

class _MockEnterpriseCubit extends Mock implements EnterpriseCubit {}

String _encode(Map<String, dynamic> part) =>
    base64Url.encode(utf8.encode(jsonEncode(part))).replaceAll('=', '');

void main() {
  final uri = Uri.parse('openid4vp://?client_id=x509_hash%3Aabc');
  const dcqlQuery = {
    'credentials': [
      {'id': 'qes_attestation', 'format': 'dc+sd-jwt'},
    ],
  };
  final qesApproval = _encode({
    'type': qesApprovalTransactionType,
    'credential_ids': ['qes_attestation'],
    'documentInfos': [
      {'label': 'Contract', 'hash': 'aGFzaA=='},
    ],
  });

  late _MockScanCubit scanCubit;
  late QRCodeScanCubit cubit;

  setUp(() {
    scanCubit = _MockScanCubit();
    when(
      () => scanCubit.sendErrorToServer(
        uri: any(named: 'uri'),
        data: any(named: 'data'),
      ),
    ).thenAnswer((_) async {});

    final profileCubit = _MockProfileCubit();
    when(
      () => profileCubit.state,
    ).thenReturn(ProfileState(model: ProfileModel.empty()));

    cubit = QRCodeScanCubit(
      client: _MockDioClient(),
      scanCubit: scanCubit,
      profileCubit: profileCubit,
      credentialsCubit: _MockCredentialsCubit(),
      queryByExampleCubit: _MockQueryByExampleCubit(),
      deepLinkCubit: _MockDeepLinkCubit(),
      jwtDecode: JWTDecode(),
      beacon: _MockBeacon(),
      walletConnectCubit: _MockWalletConnectCubit(),
      secureStorageProvider: _MockSecureStorage(),
      oidc4vc: _MockOIDC4VCIClient(),
      walletCubit: _MockWalletCubit(),
      enterpriseCubit: _MockEnterpriseCubit(),
      resolvePolicy: (_) => throw UnimplementedError(),
    );
  });

  setUpAll(() => registerFallbackValue(Uri()));

  tearDown(() => cubit.close());

  group('redirect_uri alongside response_uri (OpenID4VP 1.0 §8.2)', () {
    const responseUri = 'https://verifier.example/response';

    Uri request(String responseMode, {String? redirectUri}) {
      final requestObject = {
        'client_id': 'x509_hash:abc',
        'response_type': 'vp_token',
        'response_mode': responseMode,
        'response_uri': responseUri,
        'redirect_uri': ?redirectUri,
        'nonce': 'n',
        'state': 's',
      };
      return Uri(
        scheme: 'openid4vp',
        queryParameters: {
          'client_id': 'x509_hash:abc',
          'request':
              '${_encode(const {'alg': 'ES256'})}.'
              '${_encode(requestObject)}.signature',
        },
      );
    }

    for (final responseMode in ['direct_post', 'direct_post.jwt']) {
      test('is refused with invalid_request for $responseMode', () async {
        await expectLater(
          cubit.preparePresentationProcess(
            request(responseMode, redirectUri: responseUri),
          ),
          throwsA(
            isA<ResponseMessage>().having(
              (e) => (e.data as Map)['error'],
              'error',
              'invalid_request',
            ),
          ),
        );

        final sent =
            verify(
                  () => scanCubit.sendErrorToServer(
                    uri: any(named: 'uri'),
                    data: captureAny(named: 'data'),
                  ),
                ).captured.single
                as Map<String, dynamic>;
        expect(sent['error'], 'invalid_request');
      });

      test('a response_uri alone is accepted for $responseMode', () async {
        final (responseType, _) = await cubit.preparePresentationProcess(
          request(responseMode),
        );

        expect(responseType, 'vp_token');
      });
    }
  });

  group('checkTransactionData', () {
    test('accepts a request without transaction_data', () {
      cubit.checkTransactionData(
        uri: uri,
        requestObject: const {'dcql_query': dcqlQuery},
      );

      verifyNever(
        () => scanCubit.sendErrorToServer(
          uri: any(named: 'uri'),
          data: any(named: 'data'),
        ),
      );
    });

    test('accepts a QES approval bound to a requested credential', () {
      cubit.checkTransactionData(
        uri: uri,
        requestObject: {
          'dcql_query': dcqlQuery,
          'transaction_data': [qesApproval],
        },
      );

      verifyNever(
        () => scanCubit.sendErrorToServer(
          uri: any(named: 'uri'),
          data: any(named: 'data'),
        ),
      );
    });

    test('tells the verifier invalid_transaction_data and stops', () {
      final unsupported = _encode({
        'type': 'evm.erc20_transfer',
        'credential_ids': ['qes_attestation'],
      });

      expect(
        () => cubit.checkTransactionData(
          uri: uri,
          requestObject: {
            'dcql_query': dcqlQuery,
            'transaction_data': [unsupported],
          },
        ),
        throwsA(
          isA<ResponseMessage>().having(
            (e) => (e.data as Map)['error'],
            'error',
            'invalid_transaction_data',
          ),
        ),
      );
      final sent =
          verify(
                () => scanCubit.sendErrorToServer(
                  uri: uri,
                  data: captureAny(named: 'data'),
                ),
              ).captured.single
              as Map<String, dynamic>;
      expect(sent['error'], 'invalid_transaction_data');
    });

    test('refuses a transaction bound to a credential not requested', () {
      expect(
        () => cubit.checkTransactionData(
          uri: uri,
          requestObject: {
            'dcql_query': const {'credentials': <dynamic>[]},
            'transaction_data': [qesApproval],
          },
        ),
        throwsA(isA<ResponseMessage>()),
      );
    });
  });
}
