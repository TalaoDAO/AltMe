import 'dart:convert';
import 'dart:io';

import 'package:altme/app/app.dart';
import 'package:altme/app/shared/enum/type/language_type.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/l10n/l10n.dart';
import 'package:altme/lang/cubit/lang_cubit.dart';
import 'package:altme/lang/cubit/lang_state.dart';
import 'package:altme/oidc4vc/helper_function/flatten_claims_for_display.dart';
import 'package:altme/oidc4vc/model/credential_acceptance_data.dart';
import 'package:altme/theme/app_theme/app_theme.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:oidc4vc/oidc4vc.dart';

class _MockProfileCubit extends MockCubit<ProfileState>
    implements ProfileCubit {}

class _MockLangCubit extends MockCubit<LangState> implements LangCubit {}

class _MockQRCodeScanCubit extends MockCubit<QRCodeScanState>
    implements QRCodeScanCubit {}

class _MockProfileModel extends Mock implements ProfileModel {}

class _FakeProfileState extends Fake implements ProfileState {
  _FakeProfileState(this.model);

  @override
  final ProfileModel model;

  @override
  AppStatus get status => AppStatus.idle;
}

/// The credentials of the credential details tests, with a portrait.
CredentialModel _fixture(String name) => CredentialModel.fromJson(
  jsonDecode(
        File(
          'test/dashboard/home/tab_bar/credentials/detail/view/fixtures/'
          '$name.json',
        ).readAsStringSync(),
      )
      as Map<String, dynamic>,
);

/// The mDL fixture with a JPEG 2000 portrait in place of its JPEG one.
CredentialModel _mdlWithJpeg2000Portrait() {
  final jp2 = File(
    'test/app/shared/helper_functions/fixtures/portrait.jp2',
  ).readAsBytesSync();
  final json =
      jsonDecode(
            File(
              'test/dashboard/home/tab_bar/credentials/detail/view/fixtures/'
              'mdl_with_portrait.json',
            ).readAsStringSync(),
          )
          as Map<String, dynamic>;
  ((json['data'] as Map<String, dynamic>)['credentialSubject']
          as Map<String, dynamic>)['org.iso.18013.5.1']['portrait'] =
      'data:image/jp2;base64,${base64.encode(jp2)}';
  return CredentialModel.fromJson(json);
}

void main() {
  late CredentialModel mdl;
  late CredentialModel pid;
  late _MockProfileCubit profileCubit;
  late _MockLangCubit langCubit;
  late _MockQRCodeScanCubit qrCodeScanCubit;

  setUp(() {
    mdl = _fixture('mdl_with_portrait');
    pid = _fixture('pid_sd_jwt_with_portrait');

    final profileModel = _MockProfileModel();
    when(() => profileModel.profileSetting).thenReturn(
      ProfileSetting(
        walletSecurityOptions: WalletSecurityOptions.initial(),
        selfSovereignIdentityOptions: SelfSovereignIdentityOptions.initial(),
        generalOptions: GeneralOptions.empty(),
        helpCenterOptions: HelpCenterOptions.initial(),
        settingsMenu: SettingsMenu.initial(),
        version: '1.0.0',
      ),
    );
    when(() => profileModel.isDeveloperMode).thenReturn(false);
    when(() => profileModel.profileType).thenReturn(ProfileType.defaultOne);
    profileCubit = _MockProfileCubit();
    when(() => profileCubit.state).thenReturn(_FakeProfileState(profileModel));

    langCubit = _MockLangCubit();
    when(() => langCubit.state).thenReturn(
      const LangState(locale: Locale('en'), languageType: LanguageType.phone),
    );

    qrCodeScanCubit = _MockQRCodeScanCubit();
    when(() => qrCodeScanCubit.state).thenReturn(const QRCodeScanState());
  });

  Future<void> pumpHome(WidgetTester tester, Widget home) async {
    tester.view
      ..physicalSize = const Size(1080, 2400)
      ..devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<ProfileCubit>.value(value: profileCubit),
          BlocProvider<LangCubit>.value(value: langCubit),
          BlocProvider<QRCodeScanCubit>.value(value: qrCodeScanCubit),
        ],
        child: MaterialApp(
          theme: AppTheme.seedThemeData(Brightness.dark, null),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: home,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Images decode outside the fake async zone of widget tests.
    await tester.runAsync(() async {
      for (final element in find.byType(Image).evaluate()) {
        await precacheImage((element.widget as Image).image, element);
      }
    });
    await tester.pumpAndSettle();
  }

  Widget inList(Widget child) => Scaffold(
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: child,
    ),
  );

  /// The only image is the portrait, on the card.
  void expectPortraitOnCardOnly() {
    expect(find.byType(Image), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(DefaultCardBody),
        matching: find.byType(Image),
      ),
      findsOneWidget,
    );
  }

  group('credentials list', () {
    testWidgets('shows the mDL portrait on the card', (tester) async {
      await pumpHome(
        tester,
        inList(
          CredentialsDisplayItem(
            credentialModel: mdl,
            onTap: () {},
            isDiscover: false,
          ),
        ),
      );

      expectPortraitOnCardOnly();
    });

    testWidgets('shows a JPEG 2000 mDL portrait on the card', (tester) async {
      await pumpHome(
        tester,
        inList(
          CredentialsDisplayItem(
            credentialModel: _mdlWithJpeg2000Portrait(),
            onTap: () {},
            isDiscover: false,
          ),
        ),
      );

      expectPortraitOnCardOnly();
      // The card shows the picture decoded into a bitmap Flutter reads.
      final image = tester.widget<Image>(find.byType(Image)).image;
      expect((image as MemoryImage).bytes.sublist(0, 2), ascii.encode('BM'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows the SD-JWT PID portrait on the card', (tester) async {
      await pumpHome(
        tester,
        inList(
          CredentialsDisplayItem(
            credentialModel: pid,
            onTap: () {},
            isDiscover: false,
          ),
        ),
      );

      expectPortraitOnCardOnly();
      await expectLater(
        find.byType(CredentialsDisplayItem),
        matchesGoldenFile('goldens/pid_sd_jwt_with_portrait_list_card.png'),
      );
    });

    testWidgets('shows the portrait on the card of a selectable credential', (
      tester,
    ) async {
      await pumpHome(
        tester,
        inList(
          CredentialsDisplayItem(
            credentialModel: pid,
            onTap: () {},
            isDiscover: false,
            selected: false,
          ),
        ),
      );

      expectPortraitOnCardOnly();
    });
  });

  group('CredentialDisplay in a list', () {
    Future<void> pumpListCard(WidgetTester tester, {required bool show}) =>
        pumpHome(
          tester,
          inList(
            CredentialDisplay(
              credentialModel: mdl,
              credDisplayType: CredDisplayType.List,
              profileSetting: profileCubit.state.model.profileSetting,
              isDiscover: false,
              showPortrait: show,
            ),
          ),
        );

    testWidgets('shows the portrait when asked to', (tester) async {
      await pumpListCard(tester, show: true);

      expectPortraitOnCardOnly();
    });

    testWidgets('does not show the portrait by default', (tester) async {
      await pumpListCard(tester, show: false);

      expect(find.byType(Image), findsNothing);
    });
  });

  group('Oidc4vcCredentialPickView', () {
    testWidgets('shows the mDL portrait on the card, not in the claims', (
      tester,
    ) async {
      await pumpHome(
        tester,
        BlocProvider(
          create: (_) => Oidc4vcCredentialPickCubit(itemCount: 1),
          child: Oidc4vcCredentialPickView(
            items: [
              CredentialAcceptanceItem(
                credentialDisplayName: 'mDL',
                claims: buildTranslatedClaims(
                  credentialModel: mdl,
                  languageCode: 'en',
                ),
                credentialModel: mdl,
              ),
            ],
            issuerName: 'Issuer',
            isTrusted: true,
            uri: Uri.parse('openid-credential-offer://'),
            oidc4vcParameters: Oidc4vcParameters(
              oidc4vciDraftType: OIDC4VCIDraftType.final1,
              useOAuthAuthorizationServerLink: false,
              initialUri: Uri(),
              userPinRequired: false,
              issuerState: null,
              issuer: 'https://issuer.example',
            ),
          ),
        ),
      );

      expectPortraitOnCardOnly();
      expect(find.text('Family Name'), findsOneWidget);
      expect(find.text('Portrait Capture Date'), findsOneWidget);
      expect(find.text('Portrait'), findsNothing);
    });
  });
}
