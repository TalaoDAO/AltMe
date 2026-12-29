import 'dart:convert';
import 'dart:io';

import 'package:altme/app/app.dart';
import 'package:altme/app/shared/enum/type/language_type.dart';
import 'package:altme/credentials/credentials.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/dashboard/home/tab_bar/credentials/present/pick/dcql_query/dcql_query_pick_page.dart';
import 'package:altme/dashboard/home/tab_bar/credentials/widgets/credential_summary_card.dart';
import 'package:altme/l10n/l10n.dart';
import 'package:altme/lang/cubit/lang_cubit.dart';
import 'package:altme/lang/cubit/lang_state.dart';
import 'package:altme/oidc4vc/helper_function/mdoc_credential_data.dart';
import 'package:altme/oidc4vc/model/verifier_trust_info.dart';
import 'package:altme/oidc4vc/widget/claim_rows.dart';
import 'package:altme/scan/cubit/scan_cubit.dart';
import 'package:altme/theme/app_theme/app_theme.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:platform_p256_keys/platform_p256_keys.dart';

import '../../../../../../../golden_test_config.dart';
import '../../../../../../../oidc4vc/support/issuer_signed_fixture.dart';

class _MockProfileCubit extends MockCubit<ProfileState>
    implements ProfileCubit {}

class _MockCredentialsCubit extends MockCubit<CredentialsState>
    implements CredentialsCubit {}

class _MockLangCubit extends MockCubit<LangState> implements LangCubit {}

class _MockScanCubit extends MockCubit<ScanState> implements ScanCubit {}

class _MockQRCodeScanCubit extends MockCubit<QRCodeScanState>
    implements QRCodeScanCubit {}

class _MockProfileModel extends Mock implements ProfileModel {}

class _MockPlatformP256Keys extends Mock implements PlatformP256Keys {}

class _FakeProfileState extends Fake implements ProfileState {
  _FakeProfileState(this.model);

  @override
  final ProfileModel model;

  @override
  AppStatus get status => AppStatus.idle;
}

String _encode(Map<String, dynamic> part) =>
    base64Url.encode(utf8.encode(jsonEncode(part))).replaceAll('=', '');

/// A request object asking for [credentialQuery], unsigned and without
/// transaction_data.
CredentialModel _requestObject(
  Map<String, dynamic> credentialQuery,
) => CredentialModel(
  id: 'request',
  image: 'image',
  credentialPreview: Credential.dummy(),
  shareLink: 'shareLink',
  data: const {},
  jwt:
      '${_encode(const {'alg': 'ES256', 'typ': 'oauth-authz-req+jwt'})}.'
      '${_encode({
        'client_id': 'x509_hash:SGQeavcGgNWYdvv_fQX-Dtw7ABBU-0hbbpqYdP7F744',
        'response_type': 'vp_token',
        'response_mode': 'direct_post',
        'response_uri': 'https://verifier.example/response',
        'nonce': 'n-0S6_WzA2Mj',
        'dcql_query': {
          'credentials': [credentialQuery],
        },
      })}.c2lnbmF0dXJl',
);

const _sdJwtQuery = {
  'id': 'qes_attestation',
  'format': 'dc+sd-jwt',
  'meta': {
    'vct_values': ['https://openid4vc-hub.com/credentials/qtsp-service-user'],
  },
  'claims': [
    {
      'path': ['userName'],
    },
    {
      'path': ['credentialID'],
    },
  ],
};

const _mdocQuery = {
  'id': 'mdl',
  'format': 'mso_mdoc',
  'meta': {'doctype_value': mdlDocType},
  'claims': [
    {
      'path': [mdlNameSpace, 'family_name'],
    },
    {
      'path': [mdlNameSpace, 'age_over_18'],
    },
  ],
};

CredentialModel _qesAttestation({String? id}) {
  final credential = CredentialModel.fromJson(
    jsonDecode(
          File(
            'test/dashboard/home/tab_bar/credentials/present/pick/dcql_query/'
            'fixtures/qes_attestation.json',
          ).readAsStringSync(),
        )
        as Map<String, dynamic>,
  );
  return id == null ? credential : credential.copyWith(id: id);
}

/// A 1×1 PNG.
final _png = base64.decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4z8DwHwAFAAH/'
  'iZk9HQAAAABJRU5ErkJggg==',
);

Future<CredentialModel> _mdl({Map<String, Object?>? elements}) async {
  final data = await getMdocCredentialData(
    issuerSigned: elements == null
        ? testIssuerSigned()
        : testIssuerSigned(elements: elements),
    credentialType: 'mDL',
    platformKeys: _MockPlatformP256Keys(),
  );
  return CredentialModel(
    id: 'mdl',
    image: '',
    shareLink: '',
    data: data,
    credentialPreview: Credential.dummy(),
    format: 'mso_mdoc',
    keyId: 'mdoc_1',
  );
}

void main() {
  setUpAll(() async {
    await loadAppFonts();
    registerFallbackValue(_FakeProfileState(_MockProfileModel()));
  });

  group('DcqlQueryOfferPickView share screen', () {
    late _MockProfileCubit profileCubit;
    late _MockCredentialsCubit credentialsCubit;
    late _MockLangCubit langCubit;

    setUp(() {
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
      when(
        () => profileCubit.state,
      ).thenReturn(_FakeProfileState(profileModel));
      credentialsCubit = _MockCredentialsCubit();
      langCubit = _MockLangCubit();
      when(() => langCubit.state).thenReturn(
        const LangState(locale: Locale('en'), languageType: LanguageType.phone),
      );
    });

    Widget buildSubject({
      required Map<String, dynamic> query,
      required List<CredentialModel> stored,
      VerifierTrustInfo? verifierTrustInfo,
    }) {
      when(() => credentialsCubit.state).thenReturn(
        CredentialsState(status: CredentialsStatus.idle, credentials: stored),
      );
      return MultiBlocProvider(
        providers: [
          BlocProvider<ProfileCubit>.value(value: profileCubit),
          BlocProvider<CredentialsCubit>.value(value: credentialsCubit),
          BlocProvider<LangCubit>.value(value: langCubit),
          BlocProvider<ScanCubit>.value(value: _MockScanCubit()),
          BlocProvider<QRCodeScanCubit>.value(value: _MockQRCodeScanCubit()),
        ],
        child: MaterialApp(
          theme: AppTheme.seedThemeData(Brightness.dark, null),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: DcqlQueryOfferPickView(
            uri: Uri.parse('openid4vp://authorize'),
            credential: _requestObject(query),
            issuer: Issuer.emptyIssuer('verifier.example'),
            inputDescriptorIndex: 0,
            credentialsToBePresented: const [],
            verifierTrustInfo: verifierTrustInfo,
          ),
        ),
      );
    }

    Future<void> pump(WidgetTester tester, Widget subject) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(subject);
      // The theme's Nunito weights load from the assets in the background:
      // wait for them and for the relayout they announce, which would
      // otherwise still be pending when the first test ends.
      await tester.runAsync(() async {
        await GoogleFonts.pendingFonts();
        await Future<void>.delayed(Duration.zero);
      });
      await tester.pumpAndSettle();
    }

    testWidgets('titles the screen, labels the shared data and offers Share', (
      tester,
    ) async {
      await pump(
        tester,
        buildSubject(query: _sdJwtQuery, stored: [_qesAttestation()]),
      );

      expect(find.text('Review the request'), findsOneWidget);
      expect(find.text('Data to be shared'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) => widget is MyElevatedButton && widget.text == 'Share',
        ),
        findsOneWidget,
      );
    });

    testWidgets('closes with the cross of the other screens', (tester) async {
      await pump(
        tester,
        buildSubject(query: _sdJwtQuery, stored: [_qesAttestation()]),
      );

      expect(find.byTooltip('Close'), findsOneWidget);
      expect(find.byType(WhiteCloseButton), findsNothing);
    });

    testWidgets('names the verifier with its trust mark', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(
        tester,
        buildSubject(
          query: _sdJwtQuery,
          stored: [_qesAttestation()],
          verifierTrustInfo: const VerifierTrustInfo(
            name: 'Generalitat',
            isTrusted: true,
          ),
        ),
      );

      expect(find.text('Requested by'), findsOneWidget);
      expect(find.text('Generalitat'), findsOneWidget);
      expect(find.bySemanticsLabel('Verified organisation'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('an untrusted verifier gets the warning mark', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(
        tester,
        buildSubject(
          query: _sdJwtQuery,
          stored: [_qesAttestation()],
          verifierTrustInfo: const VerifierTrustInfo(
            name: 'verifier.example',
            isTrusted: false,
          ),
        ),
      );

      expect(
        find.bySemanticsLabel('Organisation not verified'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets("has no verifier card without the verifier's details", (
      tester,
    ) async {
      await pump(
        tester,
        buildSubject(query: _sdJwtQuery, stored: [_qesAttestation()]),
      );

      expect(find.text('Requested by'), findsNothing);
    });

    testWidgets('shows the credential name and each requested value', (
      tester,
    ) async {
      await pump(
        tester,
        buildSubject(query: _sdJwtQuery, stored: [_qesAttestation()]),
      );

      expect(find.byType(CredentialSummaryCard), findsOneWidget);
      expect(find.text('QTSP user identifier'), findsOneWidget);
      expect(find.text('Signing credential identifier'), findsOneWidget);
      expect(find.text('C_1235'), findsOneWidget);
      expect(find.text('DF6757874'), findsOneWidget);
      // Not asked for, so not listed.
      expect(find.text('Signaturequalifier'), findsNothing);
      expect(find.byType(ExpansionTile), findsNothing);
    });

    testWidgets('an mdoc shows the same labels and layout as an SD-JWT', (
      tester,
    ) async {
      await pump(
        tester,
        buildSubject(query: _mdocQuery, stored: [await _mdl()]),
      );

      expect(find.text('Review the request'), findsOneWidget);
      expect(find.text('Data to be shared'), findsOneWidget);
      // No display in the metadata: the element's own name, readable.
      expect(find.text('Family Name'), findsOneWidget);
      expect(find.text('Age Over 18'), findsOneWidget);
      expect(find.text('Doe'), findsOneWidget);
    });

    testWidgets('shows an image claim as a picture, not its data: URI', (
      tester,
    ) async {
      await pump(
        tester,
        buildSubject(
          query: const {
            'id': 'mdl',
            'format': 'mso_mdoc',
            'meta': {'doctype_value': mdlDocType},
            'claims': [
              {
                'path': [mdlNameSpace, 'portrait'],
              },
            ],
          },
          stored: [
            await _mdl(elements: {'family_name': 'Doe', 'portrait': _png}),
          ],
        ),
      );

      expect(find.text('Portrait'), findsOneWidget);
      final rows = find.byType(ClaimRows);
      expect(
        find.descendant(of: rows, matching: find.byType(Image)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: rows,
          matching: find.textContaining('data:image', findRichText: true),
        ),
        findsNothing,
      );
    });

    testWidgets('shows an object or a list claim as rows, not as JSON', (
      tester,
    ) async {
      await pump(
        tester,
        buildSubject(
          query: const {
            'id': 'mdl',
            'format': 'mso_mdoc',
            'meta': {'doctype_value': mdlDocType},
            'claims': [
              {
                'path': [mdlNameSpace, 'driving_privileges'],
              },
            ],
          },
          stored: [
            await _mdl(
              elements: {
                'family_name': 'Doe',
                'driving_privileges': [
                  {'vehicle_category_code': 'A'},
                  {'vehicle_category_code': 'B'},
                ],
              },
            ),
          ],
        ),
      );

      final rows = find.byType(ClaimRows);
      expect(
        find.descendant(of: rows, matching: find.text('Driving Privileges')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: rows, matching: find.text('Vehicle Category Code')),
        findsNWidgets(2),
      );
      expect(
        find.descendant(of: rows, matching: find.text('A')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: rows, matching: find.text('B')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: rows, matching: find.textContaining('{')),
        findsNothing,
      );
    });

    testWidgets('puts the check box of the acceptance screen at the end of '
        'the card, with several candidates', (tester) async {
      await pump(
        tester,
        buildSubject(
          query: _sdJwtQuery,
          stored: [
            _qesAttestation(id: 'a'),
            _qesAttestation(id: 'b'),
          ],
        ),
      );

      final marks = find.byType(SelectionCheckBox);
      bool checked(int index) =>
          tester.widget<SelectionCheckBox>(marks.at(index)).checked;
      expect(marks, findsNWidgets(2));
      // The first match is picked.
      expect(checked(0), isTrue);
      expect(checked(1), isFalse);

      final card = find.byType(CredentialSummaryCard).first;
      final image = find.byType(CredentialCardImage).first;
      final mark = tester.getRect(marks.first);
      // Beside the picture, at the end of the card.
      expect(mark.left, greaterThanOrEqualTo(tester.getRect(image).right));
      expect(tester.getRect(card).right - mark.right, lessThan(32));

      await tester.tap(marks.last);
      await tester.pumpAndSettle();
      expect(checked(1), isTrue);

      // A tap on a card's picture picks it too.
      await tester.tap(image);
      await tester.pumpAndSettle();
      expect(checked(0), isTrue);
      expect(checked(1), isFalse);
    });

    testWidgets('checks every candidate of a query with multiple: true, and '
        'keeps at least one', (tester) async {
      await pump(
        tester,
        buildSubject(
          query: {..._sdJwtQuery, 'multiple': true},
          stored: [
            _qesAttestation(id: 'a'),
            _qesAttestation(id: 'b'),
          ],
        ),
      );

      final marks = find.byType(SelectionCheckBox);
      bool checked(int index) =>
          tester.widget<SelectionCheckBox>(marks.at(index)).checked;
      expect(marks, findsNWidgets(2));
      expect(checked(0), isTrue);
      expect(checked(1), isTrue);

      await tester.tap(marks.first);
      await tester.pumpAndSettle();
      expect(checked(0), isFalse);
      expect(checked(1), isTrue);

      // The last checked candidate stays checked.
      await tester.tap(marks.last);
      await tester.pumpAndSettle();
      expect(checked(1), isTrue);

      await tester.tap(marks.first);
      await tester.pumpAndSettle();
      expect(checked(0), isTrue);
      expect(checked(1), isTrue);
    });

    testWidgets('has no check box with a single candidate', (tester) async {
      await pump(
        tester,
        buildSubject(query: _sdJwtQuery, stored: [_qesAttestation()]),
      );

      expect(find.byType(SelectionCheckBox), findsNothing);
    });

    for (final (name, query, stored) in [
      ('sd_jwt', _sdJwtQuery, () async => _qesAttestation()),
      ('mdoc', _mdocQuery, _mdl),
    ]) {
      testWidgets('golden: $name', (tester) async {
        await pump(
          tester,
          buildSubject(
            query: query,
            stored: [await stored()],
            verifierTrustInfo: const VerifierTrustInfo(
              name: 'Generalitat Valenciana',
              isTrusted: true,
            ),
          ),
        );

        await expectLater(
          find.byType(DcqlQueryOfferPickView),
          matchesGoldenFile('goldens/share_screen/$name.png'),
        );
      });
    }
  });
}
