import 'package:altme/app/app.dart';
import 'package:altme/app/shared/alert_message/exception_message.dart';
import 'package:altme/app/shared/alert_message/message_cubit.dart';
import 'package:altme/connection_bridge/connection_bridge.dart';
import 'package:altme/credentials/credentials.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/deep_link/deep_link.dart';
import 'package:altme/enterprise/cubit/enterprise_cubit.dart';
import 'package:altme/flavor/cubit/flavor_cubit.dart';
import 'package:altme/l10n/l10n.dart';
import 'package:altme/onboarding/starter/starter.dart';
import 'package:altme/route/route.dart';
import 'package:altme/scan/scan.dart';
import 'package:altme/splash/splash.dart';
import 'package:altme/wallet/wallet.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mockingjay/mockingjay.dart';
import 'package:oidc4vc/oidc4vc.dart';
import 'package:secure_storage/secure_storage.dart';

import '../../helpers/helpers.dart';

class MockSecureStorageProvider extends Mock implements SecureStorageProvider {}

class MockSplashCubit extends MockCubit<SplashState> implements SplashCubit {}

class MockWalletCubit extends MockCubit<WalletState> implements WalletCubit {
  @override
  final state = WalletState(
    cryptoAccount: CryptoAccount(
      data: [
        CryptoAccountData(
          name: '',
          secretKey: '',
          blockchainType: BlockchainType.tezos,
          walletAddress: '',
        ),
      ],
    ),
  );
}

class MockFlavorCubit extends MockCubit<FlavorMode> implements FlavorCubit {}

class MockProfileCubit extends MockCubit<ProfileState> implements ProfileCubit {
  @override
  final state = ProfileState(
    model: ProfileModel.empty(),
    status: AppStatus.success,
  );
}

class MockCredentialsCubit extends MockCubit<CredentialsState>
    implements CredentialsCubit {
  @override
  final state = const CredentialsState();
  @override
  Future<void> loadAllCredentials() async {}
}

class MockQRCodeScanCubit extends MockCubit<QRCodeScanState>
    implements QRCodeScanCubit {
  @override
  final state = const QRCodeScanState();
}

class MockScanCubit extends MockCubit<ScanState> implements ScanCubit {
  @override
  final state = const ScanState();
}

class MockBeaconCubit extends MockCubit<BeaconState> implements BeaconCubit {
  @override
  final state = const BeaconState();
}

class MockWalletConnectCubit extends MockCubit<WalletConnectState>
    implements WalletConnectCubit {
  @override
  final state = const WalletConnectState();
}

class MockEnterpriseCubit extends MockCubit<EnterpriseState>
    implements EnterpriseCubit {
  @override
  final state = const EnterpriseState();
}

class MockAdvanceSettingsCubit extends MockCubit<AdvanceSettingsState>
    implements AdvanceSettingsCubit {
  @override
  final state = const AdvanceSettingsState(
    isGamingEnabled: true,
    isIdentityEnabled: true,
    isProfessionalEnabled: true,
    isBlockchainAccountsEnabled: true,
    isEducationEnabled: true,
    isPassEnabled: true,
    isSocialMediaEnabled: true,
    isCommunityEnabled: true,
    isOtherEnabled: true,
    isFinanceEnabled: true,
    isHumanityProofEnabled: true,
    isWalletIntegrityEnabled: true,
  );

  @override
  Future<void> initialise() async {}

  @override
  Future<void> setState(AdvanceSettingsState newState) async {}
}

class MockManageNetworkCubit extends MockCubit<ManageNetworkState>
    implements ManageNetworkCubit {
  @override
  final state = ManageNetworkState(network: TezosNetwork.mainNet());

  @override
  Future<void> loadNetwork() async {}
}

class MockTokensCubit extends MockCubit<TokensState> implements TokensCubit {
  @override
  Future<void> fetchFromZero() async {}
}

class MockNftCubit extends MockCubit<NftState> implements NftCubit {
  @override
  Future<void> fetchFromZero() async {}
}

class MockDeepLinkCubit extends MockCubit<String> implements DeepLinkCubit {}

class MockMessageCubit extends MockCubit<ExceptionMessage>
    implements MessageCubit {}

class MockRouteCubit extends MockCubit<String?> implements RouteCubit {}

class MockOIDC4VCIClient extends Mock implements OIDC4VCIClient {}

class MockRefreshingProfileCubit extends MockCubit<ProfileState>
    implements ProfileCubit {}

void main() {
  late FlavorCubit flavorCubit;
  late SplashCubit splashCubit;
  late WalletCubit walletCubit;
  late ProfileCubit profileCubit;
  late AdvanceSettingsCubit advanceSettingsCubit;
  late CredentialsCubit credentialsCubit;
  late ScanCubit scanCubit;
  late QRCodeScanCubit qRCodeScanCubit;
  late BeaconCubit beaconCubit;
  late WalletConnectCubit walletConnectCubit;
  late EnterpriseCubit enterpriseCubit;
  late ManageNetworkCubit manageNetworkCubit;
  late TokensCubit tokensCubit;
  late NftCubit nftCubit;
  late DeepLinkCubit deepLinkCubit;
  late MessageCubit messageCubit;
  late RouteCubit routeCubit;

  setUpAll(() async {
    flavorCubit = MockFlavorCubit();
    splashCubit = MockSplashCubit();
    walletCubit = MockWalletCubit();
    profileCubit = MockProfileCubit();
    advanceSettingsCubit = MockAdvanceSettingsCubit();
    credentialsCubit = MockCredentialsCubit();
    scanCubit = MockScanCubit();
    qRCodeScanCubit = MockQRCodeScanCubit();
    beaconCubit = MockBeaconCubit();
    walletConnectCubit = MockWalletConnectCubit();
    enterpriseCubit = MockEnterpriseCubit();
    manageNetworkCubit = MockManageNetworkCubit();
    tokensCubit = MockTokensCubit();
    nftCubit = MockNftCubit();
    deepLinkCubit = MockDeepLinkCubit();
    messageCubit = MockMessageCubit();
    routeCubit = MockRouteCubit();

    when(
      () => splashCubit.state,
    ).thenReturn(const SplashState(status: SplashStatus.init));
    when(() => splashCubit.initialiseApp()).thenAnswer((_) async {});
    when(() => flavorCubit.state).thenReturn(FlavorMode.development);
    when(() => deepLinkCubit.state).thenReturn('');
    when(
      () => messageCubit.state,
    ).thenReturn(ExceptionMessage(error: '', errorDescription: ''));
    when(() => routeCubit.state).thenReturn(null);
  });

  Widget makeTestableWidget({ProfileCubit? profile}) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<FlavorCubit>(create: (context) => flavorCubit),
        BlocProvider<BeaconCubit>(create: (context) => beaconCubit),
        BlocProvider<WalletConnectCubit>(
          create: (context) => walletConnectCubit,
        ),
        BlocProvider<ProfileCubit>(
          create: (context) => profile ?? profileCubit,
        ),
        BlocProvider<AdvanceSettingsCubit>(
          create: (context) => advanceSettingsCubit,
        ),
        BlocProvider<WalletCubit>(create: (context) => walletCubit),
        BlocProvider<CredentialsCubit>(create: (context) => credentialsCubit),
        BlocProvider<EnterpriseCubit>(create: (context) => enterpriseCubit),
        BlocProvider<ScanCubit>(create: (context) => scanCubit),
        BlocProvider<QRCodeScanCubit>(create: (context) => qRCodeScanCubit),
        BlocProvider<SplashCubit>(create: (context) => splashCubit),
        BlocProvider<ManageNetworkCubit>(
          create: (context) => manageNetworkCubit,
        ),
        BlocProvider<TokensCubit>(create: (context) => tokensCubit),
        BlocProvider<NftCubit>(create: (context) => nftCubit),
        BlocProvider<DeepLinkCubit>(create: (context) => deepLinkCubit),
        BlocProvider<MessageCubit>(create: (context) => messageCubit),
        BlocProvider<RouteCubit>(create: (context) => routeCubit),
      ],
      child: const MaterialApp(
        localizationsDelegates: [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: SplashView(),
      ),
    );
  }

  group('SplashPage', () {
    testWidgets('renders SplashView', (tester) async {
      await tester.pumpApp(makeTestableWidget());
      await tester.pumpAndSettle();
      expect(find.byType(SplashView), findsOneWidget);
    });
  });

  group('SplashView', () {
    group('SplashStatus.init', () {
      testWidgets('only one BasePage widget is rendered', (tester) async {
        await tester.pumpApp(makeTestableWidget());
        await tester.pumpAndSettle();
        expect(find.byType(BasePage), findsOneWidget);
      });

      testWidgets('correct image is rendered for development flavor', (
        tester,
      ) async {
        when(() => flavorCubit.state).thenReturn(FlavorMode.development);
        await tester.pumpApp(makeTestableWidget());
        await tester.pumpAndSettle();
        final Image image =
            find.byType(Image).evaluate().single.widget as Image;
        final AssetImage assetImage = image.image as AssetImage;
        expect(assetImage.assetName, equals(ImageStrings.appLogoDev));
      });

      testWidgets('correct image is rendered for staging flavor', (
        tester,
      ) async {
        when(() => flavorCubit.state).thenReturn(FlavorMode.staging);
        await tester.pumpApp(makeTestableWidget());
        await tester.pumpAndSettle();
        final Image image =
            find.byType(Image).evaluate().single.widget as Image;
        final AssetImage assetImage = image.image as AssetImage;
        expect(assetImage.assetName, equals(ImageStrings.appLogoStage));
      });

      testWidgets('correct image is rendered for production flavor', (
        tester,
      ) async {
        when(() => flavorCubit.state).thenReturn(FlavorMode.production);
        await tester.pumpApp(makeTestableWidget());
        await tester.pumpAndSettle();
        final Image image =
            find.byType(Image).evaluate().single.widget as Image;
        final AssetImage assetImage = image.image as AssetImage;
        expect(assetImage.assetName, equals(ImageStrings.appLogo));
      });

      testWidgets('loading progress is animated correctly', (tester) async {
        whenListen(
          splashCubit,
          Stream.fromIterable([
            const SplashState(status: SplashStatus.init, loadedValue: 0),
            const SplashState(status: SplashStatus.init, loadedValue: 1),
          ]),
          initialState: const SplashState(
            status: SplashStatus.init,
            loadedValue: 1,
          ),
        );
        await tester.pumpApp(makeTestableWidget());
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.byType(LoadingProgress), findsOneWidget);

        final midScale = tester.widget<LoadingProgress>(
          find.byType(LoadingProgress),
        );
        expect(midScale.value, 0.5);

        await tester.pump(const Duration(milliseconds: 250));

        final finalScale = tester.widget<LoadingProgress>(
          find.byType(LoadingProgress),
        );
        expect(finalScale.value, 1.0);
      });
    });

    group('Routing', () {
      testWidgets(
        '''navigates to StarterPage when state is SplashStatus.routeToOnboarding''',
        (tester) async {
          whenListen(
            splashCubit,
            Stream.fromIterable([
              const SplashState(status: SplashStatus.init),
              const SplashState(status: SplashStatus.routeToOnboarding),
            ]),
            initialState: const SplashState(status: SplashStatus.init),
          );

          await tester.pumpApp(makeTestableWidget());

          await tester.pumpAndSettle();
          expect(find.byType(StarterPage), findsOneWidget);
        },
      );
    });

    group('Profile not loaded yet', () {
      testWidgets('draws the splash with the AltMe branding at once', (
        tester,
      ) async {
        final profile = MockRefreshingProfileCubit();
        when(
          () => profile.state,
        ).thenReturn(ProfileState(model: ProfileModel.empty()));

        await tester.pumpApp(makeTestableWidget(profile: profile));
        await tester.pump();

        expect(find.byType(BasePage), findsOneWidget);
        expect(find.byType(WalletLogo), findsOneWidget);
        expect(find.textContaining(Parameters.appName), findsOneWidget);
      });

      testWidgets('takes the enterprise branding once the profile is loaded', (
        tester,
      ) async {
        final empty = ProfileModel.empty();
        final enterprise = empty.copyWith(
          profileType: ProfileType.enterprise,
          profileSetting: empty.profileSetting.copyWith(
            generalOptions: empty.profileSetting.generalOptions.copyWith(
              splashScreenTitle: 'Acme Wallet',
              tagLine: 'Acme tagline',
            ),
          ),
        );
        final profile = MockRefreshingProfileCubit();
        when(() => profile.oidc4vc).thenReturn(MockOIDC4VCIClient());
        whenListen(
          profile,
          Stream.fromIterable([
            ProfileState(model: empty, status: AppStatus.loading),
            ProfileState(model: enterprise, status: AppStatus.success),
          ]),
          initialState: ProfileState(model: empty),
        );

        await tester.pumpApp(makeTestableWidget(profile: profile));
        await tester.pumpAndSettle();

        expect(find.text('Acme Wallet'), findsOneWidget);
        expect(find.text('Acme tagline'), findsOneWidget);
      });
    });

    group('Profile refresh', () {
      testWidgets(
        'keeps the splash on screen when the profile leaves success',
        (tester) async {
          registerFallbackValue(MockQRCodeScanCubit());
          final profile = MockRefreshingProfileCubit();
          when(() => profile.oidc4vc).thenReturn(MockOIDC4VCIClient());
          when(
            () => credentialsCubit.addWalletCredential(
              qrCodeScanCubit: any(named: 'qrCodeScanCubit'),
              profileLinkedId: any(named: 'profileLinkedId'),
            ),
          ).thenAnswer((_) async {});
          // What refreshHighAssuranceProfile emits once the wallet provider
          // configuration arrives.
          whenListen(
            profile,
            Stream.fromIterable([
              ProfileState(
                model: ProfileModel.empty(),
                status: AppStatus.loading,
              ),
              ProfileState(
                model: ProfileModel.empty(),
                status: AppStatus.addEuropeanProfile,
              ),
            ]),
            initialState: ProfileState(
              model: ProfileModel.empty(),
              status: AppStatus.success,
            ),
          );

          await tester.pumpApp(makeTestableWidget(profile: profile));
          await tester.pumpAndSettle();

          expect(find.byType(BasePage), findsOneWidget);
          expect(find.byType(WalletLogo), findsOneWidget);
        },
      );
    });
  });
}
