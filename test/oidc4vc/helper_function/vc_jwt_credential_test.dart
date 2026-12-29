import 'package:altme/app/app.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/oidc4vc/helper_function/vc_jwt_credential.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trusted_list/trusted_list.dart';

import '../../mdoc_proximity/support/reader_test_pki.dart';
import '../support/vc_jwt_fixture.dart';

const _vcType = 'ExampleEaaCredential';

TrustedList _trustedList({
  TrustedEntityType type = TrustedEntityType.issuer,
  List<String> vcTypes = const [_vcType],
}) => TrustedList(
  ecosystem: 'test',
  lastUpdated: '2026-12-29',
  entities: [
    TrustedEntity(
      id: 'https://issuer.example/',
      type: type,
      name: 'Test issuer root',
      rootCertificates: const [testIaca],
      vcTypes: vcTypes,
    ),
  ],
);

CredentialModel _stored(String vcJwt, {String format = 'vc+jwt'}) {
  final data = vcJwtCredentialData(vcJwt);
  return CredentialModel.fromJson({
    ...data,
    'credentialPreview': data,
    'format': format,
  });
}

void main() {
  group('vcJwtCredentialData', () {
    test('is the payload, with the JWS and the validity dates', () async {
      final credential = vcdm2Credential();
      final vcJwt = await signTestVcJwt(credential);

      final data = vcJwtCredentialData(' $vcJwt\n');

      expect(data, {
        ...credential,
        'jwt': vcJwt,
        'expirationDate': credential['validUntil'],
        'issuanceDate': credential['validFrom'],
      });
    });

    test('has no dates the credential does not give', () async {
      final data = vcJwtCredentialData(
        await signTestVcJwt(vcdm2Credential({'validUntil': null})),
      );

      expect(data, isNot(contains('expirationDate')));
      expect(data, contains('issuanceDate'));
    });

    test('rejects what is not a compact JWS', () {
      expect(
        () => vcJwtCredentialData('not.a-jws'),
        throwsA(
          isA<ResponseMessage>().having(
            (message) => message.data?['error'],
            'error',
            'invalid_format',
          ),
        ),
      );
    });
  });

  group('vcJwtIssuerName', () {
    test('reads issuing_authority in the language asked', () {
      final issuer = {
        'id': 'https://issuer.example',
        'issuing_authority': {'en': 'Authority', 'fr': 'Autorité'},
      };
      expect(vcJwtIssuerName(issuer, 'fr'), 'Autorité');
      expect(vcJwtIssuerName(issuer, 'de'), 'Authority');
    });

    test('takes issuing_authority before name', () {
      expect(
        vcJwtIssuerName({
          'issuing_authority': 'Authority',
          'name': 'Name',
        }, 'en'),
        'Authority',
      );
    });

    test('reads VCDM 2.0 language value objects of name', () {
      final issuer = {
        'name': [
          {'@value': 'Name', '@language': 'en'},
          {'@value': 'Nom', '@language': 'fr'},
        ],
      };
      expect(vcJwtIssuerName(issuer, 'fr'), 'Nom');
      expect(vcJwtIssuerName({'name': issuer['name']}, 'es'), 'Name');
      expect(
        vcJwtIssuerName({
          'name': {'@value': 'Name', '@language': 'en'},
        }, 'fr'),
        'Name',
      );
    });

    test('is null for an issuer URL or an issuer without a name', () {
      expect(vcJwtIssuerName('https://issuer.example', 'en'), isNull);
      expect(vcJwtIssuerName({'id': 'https://issuer.example'}, 'en'), isNull);
      expect(vcJwtIssuerName({'name': ''}, 'en'), isNull);
    });
  });

  group('vcJwtPreviewData', () {
    test('shows the first subject, issued by the issuer name', () {
      final preview = vcJwtPreviewData(
        vcdm2Credential({
          'credentialSubject': [
            {'id': 'urn:uuid:first', 'family_name': 'Doe'},
            {'id': 'urn:uuid:second'},
          ],
        }),
        'fr',
      );

      expect(preview['credentialSubject'], {
        'id': 'urn:uuid:first',
        'family_name': 'Doe',
        'issuedBy': {'name': 'Autorité'},
      });
      final card = Credential.fromJson(preview);
      expect(card.credentialSubjectModel.issuedBy?.name, 'Autorité');
    });

    test('keeps an issuedBy the subject has', () {
      final preview = vcJwtPreviewData(
        vcdm2Credential({
          'credentialSubject': {
            'id': 'urn:uuid:holder',
            'issuedBy': {'name': 'Own'},
          },
        }),
        'en',
      );

      expect((preview['credentialSubject'] as Map)['issuedBy'], {
        'name': 'Own',
      });
    });
  });

  group('isVcJwtIssuerTrusted', () {
    Future<String> withChain(List<String> chain) =>
        signTestVcJwt(vcdm2Credential(), header: {'x5c': chain});

    test('trusts a chain signed by the root of an issuer entry', () async {
      expect(
        isVcJwtIssuerTrusted(
          vcJwt: await withChain([testDs, testIaca]),
          trustedList: _trustedList(),
          vcTypes: const [_vcType],
        ),
        isTrue,
      );
    });

    test('does not trust a chain no listed root signed', () async {
      expect(
        isVcJwtIssuerTrusted(
          vcJwt: await withChain([rogueDs]),
          trustedList: _trustedList(),
          vcTypes: const [_vcType],
        ),
        isFalse,
      );
    });

    test(
      'does not trust an entry of another role or for other types',
      () async {
        final vcJwt = await withChain([testDs]);
        expect(
          isVcJwtIssuerTrusted(
            vcJwt: vcJwt,
            trustedList: _trustedList(type: TrustedEntityType.verifier),
            vcTypes: const [_vcType],
          ),
          isFalse,
        );
        expect(
          isVcJwtIssuerTrusted(
            vcJwt: vcJwt,
            trustedList: _trustedList(),
            vcTypes: const ['OtherCredential'],
          ),
          isFalse,
        );
      },
    );

    test('does not trust a credential without x5c, or no JWS', () async {
      expect(
        isVcJwtIssuerTrusted(
          vcJwt: await signTestVcJwt(vcdm2Credential()),
          trustedList: _trustedList(),
          vcTypes: const [_vcType],
        ),
        isFalse,
      );
      expect(
        isVcJwtIssuerTrusted(
          vcJwt: 'not a jws',
          trustedList: _trustedList(),
          vcTypes: const [_vcType],
        ),
        isFalse,
      );
    });
  });

  group('areVcJwtIssuersTrusted', () {
    test('needs every credential to be a trusted vc+jwt', () async {
      final trusted = _stored(
        await signTestVcJwt(
          vcdm2Credential(),
          header: {
            'x5c': [testDs],
          },
        ),
      );
      final untrusted = _stored(await signTestVcJwt(vcdm2Credential()));
      final sdJwt = _stored(
        await signTestVcJwt(
          vcdm2Credential(),
          header: {
            'x5c': [testDs],
          },
        ),
        format: 'dc+sd-jwt',
      );

      bool trustedFor(List<CredentialModel> credentials) =>
          areVcJwtIssuersTrusted(
            credentials: credentials,
            trustedList: _trustedList(),
            vcTypes: const [_vcType],
          );

      expect(trustedFor([trusted, trusted]), isTrue);
      expect(trustedFor([trusted, untrusted]), isFalse);
      expect(trustedFor([trusted, sdJwt]), isFalse);
      expect(trustedFor(const []), isFalse);
    });
  });
}
