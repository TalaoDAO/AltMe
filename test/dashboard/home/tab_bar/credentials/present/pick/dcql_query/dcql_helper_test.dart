import 'dart:convert';

import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/dashboard/home/tab_bar/credentials/present/pick/dcql_query/dcql_helper.dart';
import 'package:dcql/dcql.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:oidc4vc/oidc4vc.dart';

class _MockCredential extends Mock implements Credential {}

String _encode(Map<String, dynamic> part) =>
    base64Url.encode(utf8.encode(jsonEncode(part))).replaceAll('=', '');

void main() {
  const qtspVct = 'https://openid4vc-hub.com/credentials/qtsp-service-user';
  final issuerJwt =
      '${_encode({'alg': 'ES256', 'typ': 'dc+sd-jwt'})}.'
      '${_encode({'vct': qtspVct})}'
      '.signature';
  final uri = Uri.parse(
    'openid4vp://?client_id=x509_hash%3Aabc&nonce=n-0S6_WzA2Mj',
  );
  final transactionDataTypes = TransactionDataTypes([
    const QesApprovalTransactionType(),
  ]);
  final transactionData = transactionDataTypes.parse(
    [
      _encode({
        'type': qesApprovalTransactionType,
        'credential_ids': ['qes_attestation'],
        'documentInfos': [
          {'label': 'Contract', 'hash': 'aGFzaA=='},
        ],
      }),
    ],
    credentialQueryIds: {'qes_attestation'},
  );
  final transactionClaims = transactionDataTypes.keyBindingClaims(
    transactionData,
  );

  CredentialModel credential() => CredentialModel(
    id: 'qes',
    image: '',
    shareLink: '',
    data: const {
      'cnf': {
        'jwk': {'kty': 'EC', 'crv': 'P-256', 'x': 'x', 'y': 'y'},
      },
    },
    credentialPreview: _MockCredential(),
    jwt: '$issuerJwt~',
    format: 'dc+sd-jwt',
    keyId: 'credential-key',
  );

  group('buildPresentation', () {
    late List<Map<String, dynamic>> signedPayloads;

    JwtSigner signer(String keyId) => (header, payload) async {
      signedPayloads.add(payload);
      return 'kb.jwt.signature';
    };

    setUp(() => signedPayloads = []);

    test('adds the transaction claims to the Key Binding JWT', () async {
      final presentation = await buildPresentation(
        credential: credential(),
        requestedPaths: const [],
        uri: uri,
        privateKey: const {},
        proofHeaderType: ProofHeaderType.jwk,
        credentialKeySigner: signer,
        transactionClaims: transactionClaims,
      );

      expect(presentation, '$issuerJwt~kb.jwt.signature');
      final payload = signedPayloads.single;
      expect(payload['aud'], 'x509_hash:abc');
      expect(payload['nonce'], 'n-0S6_WzA2Mj');
      expect(payload['sd_hash'], sh256Hash('$issuerJwt~'));
      expect(
        payload['transaction_data_hashes'],
        transactionClaims['transaction_data_hashes'],
      );
      expect(payload['transaction_data_hashes_alg'], 'sha-256');
      expect(
        payload[qesApprovalClaim],
        base64.encode(transactionData.single.digest),
      );
    });

    test('adds no transaction claim when none is given', () async {
      await buildPresentation(
        credential: credential(),
        requestedPaths: const [],
        uri: uri,
        privateKey: const {},
        proofHeaderType: ProofHeaderType.jwk,
        credentialKeySigner: signer,
      );

      expect(
        signedPayloads.single.keys,
        unorderedEquals(['nonce', 'aud', 'iat', 'sd_hash']),
      );
    });
  });

  group('selectMatchPerCredential', () {
    const vct = 'https://openid4vc-hub.com/credentials/qtsp-service-user';

    SdJwtDigitalCredential sdJwt(String name) =>
        SdJwtDigitalCredential.fromSdJwt(
          sdJwtToken:
              '${_encode({'alg': 'ES256', 'typ': 'dc+sd-jwt'})}.'
              '${_encode({'vct': vct, 'name': name, '_sd_alg': 'sha-256'})}'
              '.signature~',
        );

    final query = DcqlCredentialQuery.fromJson({
      'credentials': [
        {
          'id': 'qes_attestation',
          'format': 'dc+sd-jwt',
          'meta': {
            'vct_values': [vct],
          },
        },
      ],
    });
    late DcqlQueryResult result;
    late List<DigitalCredential> held;

    setUp(() {
      held = [sdJwt('first'), sdJwt('second')];
      result = query.query(held);
    });

    test('keeps every match of the query before a selection', () {
      expect(result.verifiableCredentials['qes_attestation'], hasLength(2));
    });

    test('presents the first match when nothing is selected', () {
      final selected = selectMatchPerCredential(result, const {});

      expect(
        selected.verifiableCredentials['qes_attestation']!.single,
        same(held[0]),
      );
    });

    test('presents the match the user selected', () {
      final selected = selectMatchPerCredential(result, const {
        'qes_attestation': {1},
      });

      expect(
        selected.verifiableCredentials['qes_attestation']!.single,
        same(held[1]),
      );
    });

    test('gives the wallet credential of each presented match', () {
      final wallet = [
        credential().copyWith(id: 'first'),
        credential().copyWith(id: 'second'),
      ];

      final presented = presentedCandidates(
        selectMatchPerCredential(result, const {
          'qes_attestation': {1},
        }),
        held,
        wallet,
      );

      expect(presented.map((c) => c.id), ['second']);
    });

    test('presents one match when several are selected without multiple', () {
      final selected = selectMatchPerCredential(result, const {
        'qes_attestation': {0, 1},
      });

      expect(selected.verifiableCredentials['qes_attestation'], hasLength(1));
    });

    test('a tap picks that match alone without multiple', () {
      expect(toggleMatch(result, const {}, 'qes_attestation', 1), {
        'qes_attestation': {1},
      });
      expect(
        toggleMatch(
          result,
          const {
            'qes_attestation': {1},
          },
          'qes_attestation',
          1,
        ),
        {
          'qes_attestation': {1},
        },
      );
    });

    group('with multiple: true', () {
      final multipleQuery = DcqlCredentialQuery.fromJson({
        'credentials': [
          {
            'id': 'bank_accounts',
            'format': 'dc+sd-jwt',
            'multiple': true,
            'meta': {
              'vct_values': [vct],
            },
            'claims': [
              {
                'path': ['name'],
              },
            ],
          },
        ],
      });
      late DcqlQueryResult multipleResult;

      setUp(() {
        held = [sdJwt('first'), sdJwt('second'), sdJwt('third')];
        multipleResult = multipleQuery.query(held);
      });

      test('presents every match when nothing is selected', () {
        final selected = selectMatchPerCredential(multipleResult, const {});

        expect(selected.verifiableCredentials['bank_accounts'], [
          same(held[0]),
          same(held[1]),
          same(held[2]),
        ]);
      });

      test('presents the matches the user selected, in their order', () {
        final selected = selectMatchPerCredential(multipleResult, const {
          'bank_accounts': {2, 0},
        });

        expect(selected.verifiableCredentials['bank_accounts'], [
          same(held[0]),
          same(held[2]),
        ]);
      });

      test('a tap leaves out a selected match and adds it back', () {
        final without = toggleMatch(
          multipleResult,
          const {},
          'bank_accounts',
          1,
        );
        expect(without, {
          'bank_accounts': {0, 2},
        });

        expect(toggleMatch(multipleResult, without, 'bank_accounts', 1), {
          'bank_accounts': {0, 2, 1},
        });
      });

      test('a tap cannot leave out the last selected match', () {
        const selection = {
          'bank_accounts': {2},
        };

        expect(
          toggleMatch(multipleResult, selection, 'bank_accounts', 2),
          same(selection),
        );
      });

      test('builds one presentation per selected credential', () async {
        final wallet = [
          for (final id in ['first', 'second', 'third'])
            credential().copyWith(id: id, data: const {}, jwt: '$issuerJwt~'),
        ];

        final vpToken = await buildVpToken(
          selectMatchPerCredential(multipleResult, const {
            'bank_accounts': {0, 2},
          }),
          held,
          wallet,
          uri,
          const {},
          ProofHeaderType.kid,
          transactionDataTypes: transactionDataTypes,
        );

        expect(vpToken['bank_accounts'], hasLength(2));
      });
    });
  });
}
