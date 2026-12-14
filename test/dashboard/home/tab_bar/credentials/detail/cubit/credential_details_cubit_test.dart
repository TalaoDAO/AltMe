import 'dart:convert';
import 'dart:io';

import 'package:altme/app/app.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:did_kit/did_kit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jwt_decode/jwt_decode.dart';
import 'package:mocktail/mocktail.dart';
import 'package:secure_storage/secure_storage.dart';

class _MockDioClient extends Mock implements DioClient {}

class _MockDIDKitProvider extends Mock implements DIDKitProvider {}

class _MockSecureStorageProvider extends Mock
    implements SecureStorageProvider {}

class _MockProfileCubit extends MockCubit<ProfileState>
    implements ProfileCubit {}

/// The Greek demo PID of the Pixel 6, without its JWT, expired yesterday
/// and without a `status` claim.
CredentialModel _expiredCredential() {
  final json =
      jsonDecode(
            File(
              'test/dashboard/home/tab_bar/credentials/detail/view/fixtures/'
              'pid_sd_jwt_with_portrait.json',
            ).readAsStringSync(),
          )
          as Map<String, dynamic>;
  json['jwt'] = null;
  final yesterday = DateTime.now().subtract(const Duration(days: 1));
  json['expirationDate'] = '${yesterday.millisecondsSinceEpoch ~/ 1000}';
  return CredentialModel.fromJson(json);
}

void main() {
  late _MockProfileCubit profileCubit;

  setUp(() {
    profileCubit = _MockProfileCubit();
    // The security level is off: the validity is still shown.
    when(
      () => profileCubit.state,
    ).thenReturn(ProfileState(model: ProfileModel.empty()));
  });

  CredentialDetailsCubit buildCubit() => CredentialDetailsCubit(
    didKitProvider: _MockDIDKitProvider(),
    secureStorageProvider: _MockSecureStorageProvider(),
    client: _MockDioClient(),
    jwtDecode: JWTDecode(),
    profileCubit: profileCubit,
  );

  group('CredentialDetailsCubit.verifyCredential', () {
    blocTest<CredentialDetailsCubit, CredentialDetailsState>(
      'shows an expired credential without a status as expired, with the '
      'security level off',
      build: buildCubit,
      act: (cubit) => cubit.verifyCredential(_expiredCredential()),
      expect: () => const [
        CredentialDetailsState(status: AppStatus.loading),
        CredentialDetailsState(
          status: AppStatus.idle,
          credentialStatus: CredentialStatus.expired,
        ),
      ],
    );
  });
}
