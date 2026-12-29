import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:altme/app/app.dart';
import 'package:altme/app/shared/enum/type/language_type.dart';
import 'package:altme/credentials/credentials.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/lang/cubit/lang_cubit.dart';
import 'package:altme/lang/cubit/lang_state.dart';
import 'package:altme/oidc4vc/helper_function/add_oidc4vc_credential.dart';
import 'package:altme/oidc4vc/model/credential_acceptance_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jwt_decode/jwt_decode.dart';
import 'package:mocktail/mocktail.dart';
import 'package:platform_p256_keys/platform_p256_keys.dart';

import '../support/issuer_signed_fixture.dart';
import '../support/vc_jwt_fixture.dart';

class _MockCredentialsCubit extends Mock implements CredentialsCubit {}

class _MockProfileCubit extends Mock implements ProfileCubit {}

class _MockLangCubit extends Mock implements LangCubit {}

class _MockProfileModel extends Mock implements ProfileModel {}

class _MockPlatformP256Keys extends Mock implements PlatformP256Keys {}

class _FakeProfileState extends Fake implements ProfileState {
  _FakeProfileState(this.model);

  @override
  final ProfileModel model;
}

/// The SEC1 point of a test key whose coordinates are all [byte].
Uint8List _point(int byte) => Uint8List.fromList([
  0x04,
  ...List.filled(32, byte),
  ...List.filled(32, byte + 1),
]);

/// A [CredentialsCubit] whose profile is custom and whose language is
/// [languageCode].
_MockCredentialsCubit _credentialsCubit({String languageCode = 'en'}) {
  final profileModel = _MockProfileModel();
  when(() => profileModel.profileType).thenReturn(ProfileType.custom);
  final langCubit = _MockLangCubit();
  when(() => langCubit.state).thenReturn(
    LangState(locale: Locale(languageCode), languageType: LanguageType.en),
  );
  final profileCubit = _MockProfileCubit();
  when(() => profileCubit.state).thenReturn(_FakeProfileState(profileModel));
  when(() => profileCubit.langCubit).thenReturn(langCubit);
  final credentialsCubit = _MockCredentialsCubit();
  when(() => credentialsCubit.profileCubit).thenReturn(profileCubit);
  return credentialsCubit;
}

void main() {
  group('buildCredentialAcceptanceItem with platform keys', () {
    late _MockCredentialsCubit credentialsCubit;
    late _MockPlatformP256Keys keys;
    const points = {'mdoc_a': 3, 'mdoc_b': 5, 'mdoc_c': 7};

    setUp(() {
      credentialsCubit = _credentialsCubit();

      keys = _MockPlatformP256Keys();
      for (final MapEntry(key: alias, value: byte) in points.entries) {
        when(() => keys.find(alias)).thenAnswer(
          (_) async => PlatformP256Key(
            alias: alias,
            publicKey: _point(byte),
            hardwareBacked: true,
          ),
        );
      }
      when(() => keys.delete(any())).thenAnswer((_) async {});
    });

    Map<String, dynamic> response(List<int> devicePoints) => {
      'credentials': [
        for (final byte in devicePoints)
          {'credential': testIssuerSigned(devicePoint: _point(byte))},
      ],
    };

    Future<CredentialAcceptanceItem> build(
      Map<String, dynamic> encoded,
      List<String> keyIds,
    ) => buildCredentialAcceptanceItem(
      encodedCredentialFromOIDC4VC: encoded,
      credentialsCubit: credentialsCubit,
      credentialType: 'mDL',
      format: 'mso_mdoc',
      openIdConfiguration: null,
      jwtDecode: JWTDecode(),
      keyIds: keyIds,
      platformKeys: keys,
    );

    test('stores every copy with the key it is bound to, whatever the order '
        'of the response', () async {
      // The conformance suite returns the credentials in reverse order of
      // the proofs.
      final item = await build(response([7, 5, 3]), [
        'mdoc_a',
        'mdoc_b',
        'mdoc_c',
      ]);

      final models = item.credentialModels;
      expect(models.map((m) => m.keyId), ['mdoc_c', 'mdoc_b', 'mdoc_a']);
      expect(models.map((m) => m.id).toSet(), hasLength(3));
      final batchId = models.first.batchId;
      expect(batchId, isNotNull);
      expect(models.map((m) => m.batchId), everyElement(batchId));
      verifyNever(() => keys.delete(any()));
    });

    test('deletes the keys no credential is bound to', () async {
      final item = await build(response([3, 5]), [
        'mdoc_a',
        'mdoc_b',
        'mdoc_c',
      ]);

      expect(item.credentialModels, hasLength(2));
      verify(() => keys.delete('mdoc_c')).called(1);
      verifyNever(() => keys.delete('mdoc_a'));
      verifyNever(() => keys.delete('mdoc_b'));
    });

    test('a single copy is not a batch', () async {
      final item = await build(response([3]), ['mdoc_a']);

      expect(item.batchCopies, isEmpty);
      expect(item.credentialModel.keyId, 'mdoc_a');
      expect(item.credentialModel.batchId, isNull);
    });

    test('rejects a response bound to none of the keys, and deletes them', () {
      expect(
        () => build(response([9]), ['mdoc_a', 'mdoc_b']),
        throwsA(isA<ResponseMessage>()),
      );
    });

    test('a key the response is not bound to is deleted even when it is '
        'rejected', () async {
      await expectLater(
        build(response([9]), ['mdoc_a']),
        throwsA(isA<ResponseMessage>()),
      );

      verify(() => keys.delete('mdoc_a')).called(1);
    });
  });

  group('buildCredentialAcceptanceItem for vc+jwt', () {
    Future<CredentialAcceptanceItem> build(
      Object encoded, {
      String languageCode = 'en',
      List<String> keyIds = const [],
      PlatformP256Keys platformKeys = const PlatformP256Keys(),
    }) => buildCredentialAcceptanceItem(
      encodedCredentialFromOIDC4VC: encoded,
      credentialsCubit: _credentialsCubit(languageCode: languageCode),
      credentialType: 'ExampleEaaCredential',
      format: 'vc+jwt',
      openIdConfiguration: null,
      jwtDecode: JWTDecode(),
      keyIds: keyIds,
      platformKeys: platformKeys,
    );

    test('stores the compact JWS, with its payload as data', () async {
      final credential = vcdm2Credential();
      final vcJwt = await signTestVcJwt(credential);

      final item = await build({
        'credentials': [
          {'credential': vcJwt},
        ],
      }, languageCode: 'fr');

      final model = item.credentialModel;
      expect(model.format, 'vc+jwt');
      expect(model.jwt, vcJwt);
      expect(model.id, credential['id']);
      expect(model.data['credentialSubject'], credential['credentialSubject']);
      expect(model.data['cnf'], credential['cnf']);
      expect(model.expirationDate, credential['validUntil']);
      expect(model.issuer, vcJwtIssuer);
      expect(
        model.credentialPreview.credentialSubjectModel.issuedBy?.name,
        'Autorité',
      );
      expect(model.keyId, isNull);
      expect(
        item.claims.map((claim) => (claim.label, claim.value)),
        [('family_name', 'Doe'), ('given_name', 'Jane')],
      );
    });

    test('reads the draft 13 credential response', () async {
      final vcJwt = await signTestVcJwt(vcdm2Credential());

      final item = await build({'credential': vcJwt});

      expect(item.credentialModel.jwt, vcJwt);
    });

    test('keeps several subjects, and shows the first', () async {
      final item = await build({
        'credential': await signTestVcJwt(
          vcdm2Credential({
            'credentialSubject': [
              {'id': 'urn:uuid:a', 'family_name': 'Doe'},
              {'id': 'urn:uuid:b', 'family_name': 'Roe'},
            ],
          }),
        ),
      });

      final model = item.credentialModel;
      expect(model.data['credentialSubject'], hasLength(2));
      expect(model.credentialPreview.credentialSubjectModel.id, 'urn:uuid:a');
    });

    test('keeps the platform key a copy is bound to', () async {
      final keys = _MockPlatformP256Keys();
      final holder = publicJwkOf(vcJwtHolderJwk);
      Uint8List coordinate(String value) =>
          base64Url.decode(base64Url.normalize(value));
      when(() => keys.find('sdjwt_a')).thenAnswer(
        (_) async => PlatformP256Key(
          alias: 'sdjwt_a',
          publicKey: Uint8List.fromList([
            0x04,
            ...coordinate(holder['x'] as String),
            ...coordinate(holder['y'] as String),
          ]),
          hardwareBacked: true,
        ),
      );

      final item = await build(
        {
          'credentials': [
            {'credential': await signTestVcJwt(vcdm2Credential())},
          ],
        },
        keyIds: ['sdjwt_a'],
        platformKeys: keys,
      );

      expect(item.credentialModel.keyId, 'sdjwt_a');
      verifyNever(() => keys.delete(any()));
    });

    test('rejects a response without a compact JWS', () {
      expect(
        () => build({
          'credentials': [
            {'credential': 'not a jws'},
          ],
        }),
        throwsA(isA<ResponseMessage>()),
      );
      expect(
        () => build({
          'credentials': [
            {'credential': 42},
          ],
        }),
        throwsA(isA<ResponseMessage>()),
      );
    });
  });
}
