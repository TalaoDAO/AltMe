import 'dart:ui';

import 'package:altme/app/app.dart';
import 'package:altme/app/shared/enum/type/language_type.dart';
import 'package:altme/credentials/credentials.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/lang/cubit/lang_cubit.dart';
import 'package:altme/lang/cubit/lang_state.dart';
import 'package:altme/oidc4vc/helper_function/add_oidc4vc_credential.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jwt_decode/jwt_decode.dart';
import 'package:mocktail/mocktail.dart';
import 'package:oidc4vc/oidc4vc.dart';

import '../../test_objects.dart';
import '../support/vc_jwt_fixture.dart';

class _MockCredentialsCubit extends Mock implements CredentialsCubit {}

class _MockProfileCubit extends Mock implements ProfileCubit {}

class _MockLangCubit extends Mock implements LangCubit {}

class _MockProfileModel extends Mock implements ProfileModel {}

class _MockQRCodeScanCubit extends Mock implements QRCodeScanCubit {}

class _FakeProfileState extends Fake implements ProfileState {
  _FakeProfileState(this.model);

  @override
  final ProfileModel model;
}

void main() {
  const endpoint = 'https://issuer.example.com/notification';
  const metadata = OpenIdConfiguration(
    requirePushedAuthorizationRequests: false,
    rawConfiguration: {'notification_endpoint': endpoint},
  );

  late _MockCredentialsCubit credentialsCubit;

  setUpAll(() {
    registerFallbackValue(TEST_CREDENTIAL);
    registerFallbackValue(Uri());
    registerFallbackValue(
      const IssuanceNotification(
        endpoint: endpoint,
        notificationId: 'fallback',
        accessToken: 'fallback',
      ),
    );
  });

  setUp(() {
    final profileModel = _MockProfileModel();
    when(() => profileModel.profileType).thenReturn(ProfileType.custom);
    final langCubit = _MockLangCubit();
    when(() => langCubit.state).thenReturn(
      const LangState(locale: Locale('en'), languageType: LanguageType.en),
    );
    final profileCubit = _MockProfileCubit();
    when(() => profileCubit.state).thenReturn(_FakeProfileState(profileModel));
    when(() => profileCubit.langCubit).thenReturn(langCubit);

    credentialsCubit = _MockCredentialsCubit();
    when(() => credentialsCubit.profileCubit).thenReturn(profileCubit);
    when(() => credentialsCubit.oidc4vc).thenReturn(Oidc4vciClientFinal());
    when(
      () => credentialsCubit.insertCredential(
        credential: any(named: 'credential'),
        uri: any(named: 'uri'),
        showMessage: any(named: 'showMessage'),
      ),
    ).thenAnswer((_) async {});
  });

  Future<void> add(Map<String, dynamic> deferredResponse) =>
      addOIDC4VCCredential(
        encodedCredentialFromOIDC4VC: deferredResponse,
        credentialsCubit: credentialsCubit,
        credentialType: 'ExampleEaaCredential',
        format: 'vc+jwt',
        openIdConfiguration: metadata,
        jwtDecode: JWTDecode(),
        qrCodeScanCubit: _MockQRCodeScanCubit(),
        accessToken: 'access-token',
        dpopKey: 'dpop-key',
        issuer: 'https://issuer.example.com',
      );

  group('addOIDC4VCCredential', () {
    test('expects the notification of a deferred credential before storing '
        'it', () async {
      final credential = vcdm2Credential();

      await add({
        'credentials': [
          {'credential': await signTestVcJwt(credential)},
        ],
        'notification_id': 'n-deferred',
      });

      verifyInOrder([
        () => credentialsCubit.expectIssuanceNotification(
          credentialId: credential['id'] as String,
          notification: const IssuanceNotification(
            endpoint: endpoint,
            notificationId: 'n-deferred',
            accessToken: 'access-token',
            dpopKey: 'dpop-key',
          ),
        ),
        () => credentialsCubit.insertCredential(
          credential: any(named: 'credential'),
          uri: any(named: 'uri'),
          showMessage: true,
        ),
      ]);
    });

    test('expects no notification when the response carries none', () async {
      await add({
        'credentials': [
          {'credential': await signTestVcJwt(vcdm2Credential())},
        ],
      });

      verifyNever(
        () => credentialsCubit.expectIssuanceNotification(
          credentialId: any(named: 'credentialId'),
          notification: any(named: 'notification'),
        ),
      );
    });
  });
}
