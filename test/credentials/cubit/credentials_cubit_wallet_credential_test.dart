import 'dart:convert';

import 'package:altme/activity_log/activity_log.dart';
import 'package:altme/app/app.dart';
import 'package:altme/credentials/credentials.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/key_generator/key_generator.dart';
import 'package:altme/wallet/wallet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jwt_decode/jwt_decode.dart';
import 'package:mocktail/mocktail.dart';
import 'package:oidc4vc/oidc4vc.dart';
import 'package:secure_storage/secure_storage.dart';
import 'package:vc_data_model/vc_data_model.dart';

import '../../test_objects.dart';

class _MockCredentialsRepository extends Mock
    implements CredentialsRepository {}

class _MockProfileCubit extends Mock implements ProfileCubit {}

class _MockSecureStorageProvider extends Mock
    implements SecureStorageProvider {}

class _MockQRCodeScanCubit extends Mock implements QRCodeScanCubit {}

class _MockOidc4vci extends Mock implements OIDC4VCIClient {}

class _MockAdvanceSettingsCubit extends Mock implements AdvanceSettingsCubit {}

class _MockActivityLogManager extends Mock implements ActivityLogManager {}

class _MockKeyGenerator extends Mock implements KeyGenerator {}

class _MockWalletCubit extends Mock implements WalletCubit {}

void main() {
  final walletCredential = TEST_CREDENTIAL.copyWith(
    id: 'wallet-credential',
    profileLinkedId: ProfileType.EUDIW.getVCId,
    credentialPreview: TEST_CREDENTIAL.credentialPreview.copyWith(
      credentialSubjectModel: WalletCredentialModel(issuedBy: const Author('')),
    ),
  );

  final walletAttestation = [
    {'alg': 'ES256', 'typ': 'oauth-client-attestation+jwt'},
    {
      'iss': 'https://wallet-provider.example',
      'sub': 'wallet-instance',
      'iat': 1,
      'exp': 2,
      'cnf': {'jwk': <String, dynamic>{}},
    },
  ].map((part) => base64Url.encode(utf8.encode(jsonEncode(part)))).join('.');

  late _MockCredentialsRepository repository;
  late _MockSecureStorageProvider secureStorage;
  late CredentialsCubit cubit;

  setUpAll(() => registerFallbackValue(TEST_CREDENTIAL));

  setUp(() {
    repository = _MockCredentialsRepository();
    secureStorage = _MockSecureStorageProvider();
    final profileCubit = _MockProfileCubit();

    when(
      () => secureStorage.get(SecureStorageKeys.walletAttestationData),
    ).thenAnswer((_) async => walletAttestation);
    when(
      () => secureStorage.get(SecureStorageKeys.ssiKey),
    ).thenAnswer((_) async => 'ssi-key');
    when(() => profileCubit.state).thenReturn(
      ProfileState(
        model: ProfileModel.empty().copyWith(profileType: ProfileType.EUDIW),
      ),
    );

    cubit = CredentialsCubit(
      credentialsRepository: repository,
      secureStorageProvider: secureStorage,
      vcService: SsiVcService(),
      advanceSettingsCubit: _MockAdvanceSettingsCubit(),
      keyGenerator: _MockKeyGenerator(),
      jwtDecode: JWTDecode(),
      profileCubit: profileCubit,
      oidc4vc: _MockOidc4vci(),
      walletCubit: _MockWalletCubit(),
      activityLogManager: _MockActivityLogManager(),
    );
  });

  tearDown(() => cubit.close());

  group('CredentialsCubit.addWalletCredential', () {
    test('neither reloads the credentials nor inserts when the wallet '
        'credential is already stored', () async {
      when(
        () => repository.findAll(),
      ).thenAnswer((_) async => [TEST_CREDENTIAL, walletCredential]);
      final states = <CredentialsState>[];
      final subscription = cubit.stream.listen(states.add);

      await cubit.addWalletCredential(
        qrCodeScanCubit: _MockQRCodeScanCubit(),
        profileLinkedId: ProfileType.EUDIW.getVCId,
      );
      await subscription.cancel();

      // A reload emits CredentialsStatus.loading, which shows the loading
      // overlay over the fingerprint prompt at startup.
      expect(states, isEmpty);
      verifyNever(() => repository.insert(any()));
    });
  });
}
