import 'package:altme/app/app.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/flavor/flavor.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../helpers/helpers.dart';

class MockFlavorCubit extends MockCubit<FlavorMode> implements FlavorCubit {}

class MockProfileCubit extends MockCubit<ProfileState>
    implements ProfileCubit {}

void main() {
  final MockFlavorCubit mockFlavorCubit = MockFlavorCubit();
  final MockProfileCubit mockProfileCubit = MockProfileCubit();

  group('WalletLogo widget', () {
    testWidgets(
      'displays correct image for ProfileType.defaultOne in development',
      (WidgetTester tester) async {
        when(() => mockFlavorCubit.state).thenReturn(FlavorMode.development);
        when(() => mockProfileCubit.state).thenReturn(
          ProfileState(
            model: ProfileModel.defaultOne(
              walletProtectionType: WalletProtectionType.FA2,
              isDeveloperMode: true,
              clientId: 'clientId',
              clientSecret: 'clientSecret',
            ),
          ),
        );
        await tester.pumpApp(
          Scaffold(
            body: Builder(
              builder: (context) {
                return MultiBlocProvider(
                  providers: [
                    BlocProvider<FlavorCubit>(
                      create: (context) => mockFlavorCubit,
                    ),
                    BlocProvider<ProfileCubit>(
                      create: (context) => mockProfileCubit,
                    ),
                  ],
                  child: const WalletLogo(height: 100, width: 100),
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        final imageFinder = find.byType(Image);
        expect(imageFinder, findsOneWidget);

        final Image image = tester.widget(imageFinder);
        final AssetImage imageProvider = image.image as AssetImage;
        expect(imageProvider.assetName, ImageStrings.appLogoDev);
      },
    );

    group('ProfileType.custom', () {
      testWidgets(
        'displays correct image for ProfileType.custom in development',
        (WidgetTester tester) async {
          when(() => mockFlavorCubit.state).thenReturn(FlavorMode.development);
          when(
            () => mockProfileCubit.state,
          ).thenReturn(ProfileState(model: ProfileModel.empty()));
          await tester.pumpApp(
            Scaffold(
              body: Builder(
                builder: (context) {
                  return MultiBlocProvider(
                    providers: [
                      BlocProvider<FlavorCubit>(
                        create: (context) => mockFlavorCubit,
                      ),
                      BlocProvider<ProfileCubit>(
                        create: (context) => mockProfileCubit,
                      ),
                    ],
                    child: const WalletLogo(height: 100, width: 100),
                  );
                },
              ),
            ),
          );
          await tester.pumpAndSettle();

          final imageFinder = find.byType(Image);
          expect(imageFinder, findsOneWidget);

          final Image image = tester.widget(imageFinder);
          final AssetImage imageProvider = image.image as AssetImage;
          expect(imageProvider.assetName, ImageStrings.appLogoDev);
        },
      );

      testWidgets('displays correct image for ProfileType.custom in staging', (
        WidgetTester tester,
      ) async {
        when(() => mockFlavorCubit.state).thenReturn(FlavorMode.staging);
        when(
          () => mockProfileCubit.state,
        ).thenReturn(ProfileState(model: ProfileModel.empty()));
        await tester.pumpApp(
          Scaffold(
            body: Builder(
              builder: (context) {
                return MultiBlocProvider(
                  providers: [
                    BlocProvider<FlavorCubit>(
                      create: (context) => mockFlavorCubit,
                    ),
                    BlocProvider<ProfileCubit>(
                      create: (context) => mockProfileCubit,
                    ),
                  ],
                  child: const WalletLogo(height: 100, width: 100),
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        final imageFinder = find.byType(Image);
        expect(imageFinder, findsOneWidget);

        final Image image = tester.widget(imageFinder);
        final AssetImage imageProvider = image.image as AssetImage;
        expect(imageProvider.assetName, ImageStrings.appLogoStage);
      });

      testWidgets(
        'displays correct image for ProfileType.custom in production',
        (WidgetTester tester) async {
          when(() => mockFlavorCubit.state).thenReturn(FlavorMode.production);
          when(
            () => mockProfileCubit.state,
          ).thenReturn(ProfileState(model: ProfileModel.empty()));
          await tester.pumpApp(
            Scaffold(
              body: Builder(
                builder: (context) {
                  return MultiBlocProvider(
                    providers: [
                      BlocProvider<FlavorCubit>(
                        create: (context) => mockFlavorCubit,
                      ),
                      BlocProvider<ProfileCubit>(
                        create: (context) => mockProfileCubit,
                      ),
                    ],
                    child: const WalletLogo(height: 100, width: 100),
                  );
                },
              ),
            ),
          );
          await tester.pumpAndSettle();

          final imageFinder = find.byType(Image);
          expect(imageFinder, findsOneWidget);

          final Image image = tester.widget(imageFinder);
          final AssetImage imageProvider = image.image as AssetImage;
          expect(imageProvider.assetName, ImageStrings.appLogo);
        },
      );
    });

    testWidgets('displays correct image for '
        'ProfileType.diipv3 in production', (WidgetTester tester) async {
      when(() => mockFlavorCubit.state).thenReturn(FlavorMode.production);
      when(() => mockProfileCubit.state).thenReturn(
        ProfileState(
          model: ProfileModel.diipv5(
            walletProtectionType: WalletProtectionType.FA2,
            isDeveloperMode: true,
            clientId: 'clientId',
            clientSecret: 'clientSecret',
          ),
        ),
      );
      await tester.pumpApp(
        Scaffold(
          body: Builder(
            builder: (context) {
              return MultiBlocProvider(
                providers: [
                  BlocProvider<FlavorCubit>(
                    create: (context) => mockFlavorCubit,
                  ),
                  BlocProvider<ProfileCubit>(
                    create: (context) => mockProfileCubit,
                  ),
                ],
                child: const WalletLogo(height: 100, width: 100),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      final imageFinder = find.byType(Image);
      expect(imageFinder, findsOneWidget);

      final Image image = tester.widget(imageFinder);
      final AssetImage imageProvider = image.image as AssetImage;
      // expect(imageProvider.assetName, ImageStrings.diipLogo);
      expect(imageProvider.assetName, ImageStrings.appLogo);
    });

    testWidgets(
      'displays correct image for ProfileType.enterprise in development',
      (WidgetTester tester) async {
        when(() => mockFlavorCubit.state).thenReturn(FlavorMode.development);
        when(() => mockProfileCubit.state).thenReturn(
          ProfileState(
            model: ProfileModel(
              walletProtectionType: WalletProtectionType.pinCode,
              isDeveloperMode: false,
              profileType: ProfileType.enterprise,
              profileSetting: ProfileSetting(
                blockchainOptions: BlockchainOptions.initial(),
                discoverCardsOptions: DiscoverCardsOptions.initial(),
                generalOptions: GeneralOptions(
                  walletType: WalletAppType.altme,
                  companyName: '',
                  companyWebsite: '',
                  companyLogo: 'https://www.demo.com',
                  companyLogoLight: 'https://www.demo.com',
                  tagLine: '',
                  splashScreenTitle: '',
                  profileName: '',
                  profileVersion: '',
                  published: DateTime.now(),
                  profileId: '',
                  customerPlan: '',
                  primaryColor: '',
                ),
                helpCenterOptions: HelpCenterOptions.initial(),
                selfSovereignIdentityOptions:
                    SelfSovereignIdentityOptions.initial(),
                settingsMenu: SettingsMenu.initial(),
                version: '',
                walletSecurityOptions: WalletSecurityOptions.initial(),
              ),
            ),
          ),
        );
        await tester.pumpApp(
          Scaffold(
            body: Builder(
              builder: (context) {
                return MultiBlocProvider(
                  providers: [
                    BlocProvider<FlavorCubit>(
                      create: (context) => mockFlavorCubit,
                    ),
                    BlocProvider<ProfileCubit>(
                      create: (context) => mockProfileCubit,
                    ),
                  ],
                  child: const WalletLogo(height: 100, width: 100),
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(CachedImageFromNetwork), findsOneWidget);
      },
    );

    group('ProfileType.enterprise without a configuration logo', () {
      ProfileState enterprise({
        required String companyLogo,
        String? companyLogoLight,
      }) => ProfileState(
        model: ProfileModel(
          walletProtectionType: WalletProtectionType.pinCode,
          isDeveloperMode: false,
          profileType: ProfileType.enterprise,
          profileSetting: ProfileSetting(
            blockchainOptions: BlockchainOptions.initial(),
            discoverCardsOptions: DiscoverCardsOptions.initial(),
            generalOptions: GeneralOptions.empty().copyWith(
              companyLogo: companyLogo,
              companyLogoLight: companyLogoLight,
            ),
            helpCenterOptions: HelpCenterOptions.initial(),
            selfSovereignIdentityOptions:
                SelfSovereignIdentityOptions.initial(),
            settingsMenu: SettingsMenu.initial(),
            version: '',
            walletSecurityOptions: WalletSecurityOptions.initial(),
          ),
        ),
      );

      Future<void> pumpLogo(WidgetTester tester, ProfileState state) async {
        when(() => mockFlavorCubit.state).thenReturn(FlavorMode.production);
        when(() => mockProfileCubit.state).thenReturn(state);
        await tester.pumpApp(
          Scaffold(
            body: MultiBlocProvider(
              providers: [
                BlocProvider<FlavorCubit>.value(value: mockFlavorCubit),
                BlocProvider<ProfileCubit>.value(value: mockProfileCubit),
              ],
              child: const WalletLogo(height: 100, width: 100),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      testWidgets('shows the wallet logo when the logos are empty', (
        tester,
      ) async {
        await pumpLogo(
          tester,
          enterprise(companyLogo: '', companyLogoLight: ''),
        );

        expect(find.byType(CachedImageFromNetwork), findsNothing);
        final Image image = tester.widget(find.byType(Image));
        expect((image.image as AssetImage).assetName, ImageStrings.appLogo);
      });

      testWidgets('shows the wallet logo when the light logo is missing and '
          'the logo is empty', (tester) async {
        await pumpLogo(tester, enterprise(companyLogo: ''));

        expect(find.byType(CachedImageFromNetwork), findsNothing);
        final Image image = tester.widget(find.byType(Image));
        expect((image.image as AssetImage).assetName, ImageStrings.appLogo);
      });

      testWidgets('shows the logo when only the light logo is empty', (
        tester,
      ) async {
        await pumpLogo(
          tester,
          enterprise(
            companyLogo: 'https://www.demo.com/logo.png',
            companyLogoLight: '',
          ),
        );

        final logo = tester.widget<CachedImageFromNetwork>(
          find.byType(CachedImageFromNetwork),
        );
        expect(logo.url, 'https://www.demo.com/logo.png');
      });
    });
  });
}
