import 'dart:async';
import 'dart:convert';

import 'package:altme/app/app.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/lang/cubit/lang_cubit.dart';
import 'package:altme/lang/cubit/lang_state.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:did_kit/did_kit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jwt_decode/jwt_decode.dart';
import 'package:mocktail/mocktail.dart';
import 'package:oidc4vc/oidc4vc.dart';
import 'package:secure_storage/secure_storage.dart';

class _MockSecureStorageProvider extends Mock
    implements SecureStorageProvider {}

class _MockDIDKitProvider extends Mock implements DIDKitProvider {}

class _MockOIDC4VC extends Mock implements OIDC4VCIClient {}

class _MockLangCubit extends MockCubit<LangState> implements LangCubit {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _MockSecureStorageProvider secureStorage;
  late Map<String, String> stored;
  late ProfileSetting defaults;

  setUpAll(() async {
    defaults = await ProfileSetting.highAssurance();
  });

  setUp(() {
    stored = {};
    secureStorage = _MockSecureStorageProvider();
    when(
      () => secureStorage.get(any()),
    ).thenAnswer((call) async => stored[call.positionalArguments.first]);
    when(() => secureStorage.set(any(), any())).thenAnswer((call) async {
      stored[call.positionalArguments.first as String] =
          call.positionalArguments[1] as String;
    });
  });

  ProfileCubit build({HighAssuranceConfigurationLoader? loader}) =>
      ProfileCubit(
        secureStorageProvider: secureStorage,
        oidc4vc: _MockOIDC4VC(),
        didKitProvider: _MockDIDKitProvider(),
        langCubit: _MockLangCubit(),
        jwtDecode: JWTDecode(),
        highAssuranceConfigurationLoader:
            loader ?? () async => throw Exception('offline'),
      );

  /// A configuration the wallet provider serves, other than the defaults.
  Map<String, dynamic> served() {
    final json =
        jsonDecode(jsonEncode(defaults.toJson())) as Map<String, dynamic>;
    (json['generalOptions'] as Map<String, dynamic>)['profileVersion'] = '32';
    return json;
  }

  group('ProfileSetting.highAssurance', () {
    test('reads the hard-coded EUDI Wallet configuration', () {
      expect(defaults.generalOptions.companyName, 'EUDIW');
      expect(defaults.settingsMenu.displayProfile, isFalse);
      expect(defaults.readerRequests, hasLength(4));
    });

    test('keeps the credential metadata of the diploma reader request', () {
      final diploma = defaults.readerRequests!.singleWhere(
        (request) => request.credentialMetadata != null,
      );
      expect(diploma.credentialMetadata!.keys, diploma.docTypes);
    });
  });

  group('ProfileCubit High Assurance profile', () {
    test('loads the hard-coded configuration when none was received', () async {
      stored
        ..[SecureStorageKeys.ssiKey] = 'key'
        ..[SecureStorageKeys.profileType] = ProfileType.EUDIW.toString();
      final cubit = build();

      await cubit.stream.firstWhere(
        (state) => state.status == AppStatus.success,
      );

      expect(cubit.state.model.profileType, ProfileType.EUDIW);
      expect(cubit.state.model.profileSetting, defaults);
      await cubit.close();
    });

    test('setProfile applies the hard-coded configuration offline', () async {
      final cubit = build();

      await cubit.setProfile(ProfileType.EUDIW);

      expect(cubit.state.model.profileType, ProfileType.EUDIW);
      expect(cubit.state.model.profileSetting, defaults);
      await cubit.close();
    });

    test('a refresh stores and applies the configuration received, then adds '
        'the wallet credential', () async {
      final cubit = build(loader: () async => served());
      await cubit.setProfile(ProfileType.EUDIW);
      final statuses = <AppStatus>[];
      final subscription = cubit.stream.listen(
        (state) => statuses.add(state.status),
      );

      expect(await cubit.refreshHighAssuranceProfile(), isTrue);
      await pumpEventQueue();

      expect(
        cubit.state.model.profileSetting.generalOptions.profileVersion,
        '32',
      );
      expect(
        ProfileSetting.fromJson(
          jsonDecode(stored[SecureStorageKeys.europeanWalletProfileSetting]!)
              as Map<String, dynamic>,
        ).generalOptions.profileVersion,
        '32',
      );
      expect(statuses.last, AppStatus.addEuropeanProfile);
      await subscription.cancel();
      await cubit.close();
    });

    test(
      'a refresh on another profile stores the configuration only',
      () async {
        final cubit = build(loader: () async => served());
        final before = cubit.state.model.profileSetting;

        expect(await cubit.refreshHighAssuranceProfile(), isTrue);

        expect(cubit.state.model.profileSetting, before);
        expect(cubit.state.status, isNot(AppStatus.addEuropeanProfile));
        expect(
          stored[SecureStorageKeys.europeanWalletProfileSetting],
          isNotNull,
        );
        await cubit.close();
      },
    );

    test('a failed refresh keeps the configuration and reports the missing '
        'attestation', () async {
      final cubit = build();
      await cubit.setProfile(ProfileType.EUDIW);

      expect(await cubit.refreshHighAssuranceProfile(), isFalse);

      expect(cubit.state.model.profileSetting, defaults);
      expect(cubit.state.status, AppStatus.error);
      expect(
        (cubit.state.message?.messageHandler as ResponseMessage?)?.message,
        ResponseString.RESPONSE_STRING_walletAttestationUnavailable,
      );
      await cubit.close();
    });

    test(
      'a failed refresh stays silent when an attestation is stored',
      () async {
        stored[SecureStorageKeys.walletAttestationData] = 'attestation';
        final cubit = build();
        await cubit.setProfile(ProfileType.EUDIW);

        expect(await cubit.refreshHighAssuranceProfile(), isFalse);

        expect(cubit.state.status, isNot(AppStatus.error));
        await cubit.close();
      },
    );

    test('a failed refresh stays silent when told not to report', () async {
      final cubit = build();
      await cubit.setProfile(ProfileType.EUDIW);

      expect(
        await cubit.refreshHighAssuranceProfile(reportFailure: false),
        isFalse,
      );

      expect(cubit.state.status, isNot(AppStatus.error));
      await cubit.close();
    });

    test('overlapping refreshes share one attempt', () async {
      var calls = 0;
      final response = Completer<Map<String, dynamic>>();
      final cubit = build(
        loader: () {
          calls++;
          return response.future;
        },
      );

      final first = cubit.refreshHighAssuranceProfile();
      final second = cubit.refreshHighAssuranceProfile(reportFailure: false);
      response.complete(served());

      expect(await first, isTrue);
      expect(await second, isTrue);
      expect(calls, 1);

      await cubit.refreshHighAssuranceProfile();
      expect(calls, 2);
      await cubit.close();
    });
  });

  group('ProfileCubit.ensureHighAssuranceProfile (#3605)', () {
    late int calls;

    ProfileCubit buildCounting() => build(
      loader: () async {
        calls++;
        return served();
      },
    );

    setUp(() {
      calls = 0;
      stored[SecureStorageKeys.ssiKey] = 'key';
    });

    test('moves a wallet on another profile to High Assurance and refreshes '
        'its configuration', () async {
      stored[SecureStorageKeys.profileType] = ProfileType.custom.toString();
      final cubit = buildCounting();

      await cubit.ensureHighAssuranceProfile();
      await pumpEventQueue();

      expect(cubit.state.model.profileType, ProfileType.EUDIW);
      expect(stored[SecureStorageKeys.profileType], 'ProfileType.EUDIW');
      expect(calls, 1);
      expect(
        cubit.state.model.profileSetting.generalOptions.profileVersion,
        '32',
      );
      await cubit.close();
    });

    test('refreshes the configuration of a High Assurance wallet', () async {
      stored[SecureStorageKeys.profileType] = ProfileType.EUDIW.toString();
      final cubit = buildCounting();

      await cubit.ensureHighAssuranceProfile();
      await pumpEventQueue();

      expect(cubit.state.model.profileType, ProfileType.EUDIW);
      expect(calls, 1);
      await cubit.close();
    });

    test('keeps an enterprise wallet on its profile, unrefreshed', () async {
      stored
        ..[SecureStorageKeys.profileType] = ProfileType.enterprise.toString()
        ..[SecureStorageKeys.enterpriseProfileSetting] = jsonEncode(
          ProfileSetting.initial().toJson(),
        );
      final cubit = buildCounting();

      await cubit.ensureHighAssuranceProfile();
      await pumpEventQueue();

      expect(cubit.state.model.profileType, ProfileType.enterprise);
      expect(calls, 0);
      await cubit.close();
    });

    test(
      'decides nothing when the stored profile could not be loaded',
      () async {
        stored
          ..[SecureStorageKeys.profileType] = ProfileType.enterprise.toString()
          ..[SecureStorageKeys.oidc4VCIStack] = 'not json';
        final cubit = buildCounting();

        await cubit.ensureHighAssuranceProfile();
        await pumpEventQueue();

        expect(cubit.state.status, AppStatus.error);
        expect(stored[SecureStorageKeys.profileType], 'ProfileType.enterprise');
        expect(calls, 0);
        await cubit.close();
      },
    );
  });

  group('High Assurance trusted list (#3607)', () {
    const otherListUrl = 'https://lists.example/other.json';
    late List<Uri> downloads;
    late int status;

    setUp(() {
      downloads = [];
      status = 200;
    });

    /// Serves a trusted list named after the address it is fetched from.
    http.Client trustedListServer() => MockClient((request) async {
      downloads.add(request.url);
      return http.Response(
        jsonEncode({
          'ecosystem': request.url.toString(),
          'lastUpdated': '2026-11-20T10:53:25Z',
          'entities': <dynamic>[],
        }),
        status,
      );
    });

    /// A configuration whose trusted list is at [url].
    Map<String, dynamic> servedWithList(String url) {
      final json = served();
      (json['walletSecurityOptions']
              as Map<String, dynamic>)['trustedListUrl'] =
          url;
      return json;
    }

    String? heldList(ProfileCubit cubit) =>
        cubit.state.model.trustedList?.ecosystem;

    test('switching to High Assurance downloads its trusted list', () async {
      await http.runWithClient(() async {
        final cubit = build();

        await cubit.setProfile(ProfileType.EUDIW);
        await pumpEventQueue();

        final url = defaults.walletSecurityOptions.trustedListUrl!;
        expect(downloads, [Uri.parse(url)]);
        expect(heldList(cubit), url);
        await cubit.close();
      }, trustedListServer);
    });

    test(
      'a refresh downloads the list a new configuration points to',
      () async {
        await http.runWithClient(() async {
          final cubit = build(loader: () async => servedWithList(otherListUrl));
          await cubit.setProfile(ProfileType.EUDIW);
          await pumpEventQueue();

          expect(await cubit.refreshHighAssuranceProfile(), isTrue);

          expect(downloads.last, Uri.parse(otherListUrl));
          expect(heldList(cubit), otherListUrl);
          await cubit.close();
        }, trustedListServer);
      },
    );

    test('a refresh keeps the list downloaded today from the same '
        'address', () async {
      await http.runWithClient(() async {
        final cubit = build(loader: () async => served());
        await cubit.setProfile(ProfileType.EUDIW);
        await pumpEventQueue();

        expect(await cubit.refreshHighAssuranceProfile(), isTrue);

        expect(downloads, hasLength(1));
        await cubit.close();
      }, trustedListServer);
    });

    test('a refresh downloads the list the wallet lacks', () async {
      await http.runWithClient(() async {
        status = 500;
        final cubit = build(loader: () async => served());
        await cubit.setProfile(ProfileType.EUDIW);
        await pumpEventQueue();
        expect(heldList(cubit), isNull);
        status = 200;

        expect(await cubit.refreshHighAssuranceProfile(), isTrue);

        expect(downloads, hasLength(2));
        expect(heldList(cubit), defaults.walletSecurityOptions.trustedListUrl);
        await cubit.close();
      }, trustedListServer);
    });
  });
}
