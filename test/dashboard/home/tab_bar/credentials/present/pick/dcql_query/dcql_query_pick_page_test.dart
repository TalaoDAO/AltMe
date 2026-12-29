import 'dart:convert';
import 'dart:io';

import 'package:altme/app/app.dart';
import 'package:altme/app/shared/enum/type/language_type.dart';
import 'package:altme/credentials/credentials.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/dashboard/home/tab_bar/credentials/present/pick/dcql_query/dcql_query_pick_page.dart';
import 'package:altme/l10n/l10n.dart';
import 'package:altme/lang/cubit/lang_cubit.dart';
import 'package:altme/lang/cubit/lang_state.dart';
import 'package:altme/oidc4vc/helper_function/vc_jwt_credential.dart';
import 'package:altme/oidc4vp_transaction/qes_approval/qes_approval_card.dart';
import 'package:altme/oidc4vp_transaction/qes_approval/qes_documents_review.dart';
import 'package:altme/scan/cubit/scan_cubit.dart';
import 'package:altme/theme/app_theme/app_theme.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../../../../golden_test_config.dart';
import '../../../../../../../oidc4vc/support/vc_jwt_fixture.dart';

class _MockProfileCubit extends MockCubit<ProfileState>
    implements ProfileCubit {}

class _MockCredentialsCubit extends MockCubit<CredentialsState>
    implements CredentialsCubit {}

class _MockLangCubit extends MockCubit<LangState> implements LangCubit {}

class _MockScanCubit extends MockCubit<ScanState> implements ScanCubit {}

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

String _encode(Map<String, dynamic> part) =>
    base64Url.encode(utf8.encode(jsonEncode(part))).replaceAll('=', '');

/// The QES approval request openid4vc-hub.com/verifier/haip-verifier-2 sent
/// on 2026-10-30, exactly as its request object carried it.
const _sandboxQesApproval =
    'eyJ0eXBlIjoiaHR0cHM6Ly9jbG91ZHNpZ25hdHVyZWNvbnNvcnRpdW0ub3JnLzIwMjUvcWVz'
    'LWFwcHJvdmFsIiwibG9jYXRpb25zIjpbImh0dHBzOi8vaXN0ZWMud2FsdGlkcHJlLmFjY3Yu'
    'ZXMvY3NjL3YyIl0sImRvY3VtZW50SW5mb3MiOlt7Imhhc2giOiJzVE9nd09tKzQ3NGdGajBx'
    'MHgxaVNOc3BLcWJjc2U0SWVpcWxEZy9IV3VJPSIsImxhYmVsIjoiRG9jdW1lbnRvIGRlIHBy'
    'dWViYSIsImhhc2hUeXBlIjoiZHRic3IifV0sIm51bVNpZ25hdHVyZXMiOjEsImNyZWRlbnRp'
    'YWxfaWRzIjpbInFlc19hdHRlc3RhdGlvbiJdLCJoYXNoQWxnb3JpdGhtT0lEIjoiMi4xNi44'
    'NDAuMS4xMDEuMy40LjIuMSIsInNpZ25hdHVyZVF1YWxpZmllciI6ImV1X2VpZGFzX3FlcyIs'
    'InRyYW5zYWN0aW9uX2RhdGFfaGFzaGVzX2FsZyI6WyJzaGEtMjU2Il19';

/// The sandbox request with the content of its document in an `href`, as a
/// verifier that wants the user to read the document sends it.
final _qesApprovalWithHref = _encode({
  'type': 'https://cloudsignatureconsortium.org/2025/qes-approval',
  'credential_ids': ['qes_attestation'],
  'documentInfos': [
    {
      'label': 'Documento de prueba',
      'hash': 'sTOgwOm+474gFj0q0x1iSNspKqbcse4IeiqlDg/HWuI=',
      'href':
          'data:text/plain;base64,${base64.encode(utf8.encode('Contrato'))}',
    },
  ],
});

const _qtspVct = 'https://openid4vc-hub.com/credentials/qtsp-service-user';
const _responseUri =
    'https://openid4vc-hub.com/verifier/haip-verifier-2/response/x';

/// The request object of haip-verifier-2's document signature test: its
/// DCQL query and transaction_data, unsigned.
String _qesRequestObject(String qesApproval) =>
    '${_encode(const {'alg': 'ES256', 'typ': 'oauth-authz-req+jwt'})}.'
    '${_encode({
      'client_id': 'x509_hash:SGQeavcGgNWYdvv_fQX-Dtw7ABBU-0hbbpqYdP7F744',
      'response_type': 'vp_token',
      'response_mode': 'direct_post.jwt',
      'response_uri': _responseUri,
      'nonce': 'n-0S6_WzA2Mj',
      'dcql_query': {
        'credentials': [
          {
            'id': 'qes_attestation',
            'format': 'dc+sd-jwt',
            'meta': {
              'vct_values': [_qtspVct],
            },
            'claims': [
              {
                'path': ['credentialID'],
              },
              {
                'path': ['userName'],
              },
              {
                'path': ['signatureQualifier'],
              },
              {
                'path': ['certificateFingerprint'],
              },
            ],
            'require_cryptographic_holder_binding': true,
          },
        ],
      },
      'transaction_data': [qesApproval],
    })}.c2lnbmF0dXJl';

/// The sandbox QES attestation, as the wallet stores it, with a synthetic
/// SD-JWT carrying the four disclosures the verifier asks for.
CredentialModel _qesAttestation() => CredentialModel.fromJson(
  jsonDecode(
        File(
          'test/dashboard/home/tab_bar/credentials/present/pick/dcql_query/'
          'fixtures/qes_attestation.json',
        ).readAsStringSync(),
      )
      as Map<String, dynamic>,
);

/// A request object whose DCQL query asks a `vp+jwt` for its family name.
String _vpJwtRequestObject() =>
    '${_encode(const {'alg': 'ES256', 'typ': 'oauth-authz-req+jwt'})}.'
    '${_encode({
      'client_id': 'x509_hash:SGQeavcGgNWYdvv_fQX-Dtw7ABBU-0hbbpqYdP7F744',
      'response_type': 'vp_token',
      'response_mode': 'direct_post',
      'response_uri': _responseUri,
      'nonce': 'n-0S6_WzA2Mj',
      'dcql_query': {
        'credentials': [
          {
            'id': 'eaa',
            'format': 'vp+jwt',
            'meta': {
              'type_values': [
                ['ExampleEaaCredential'],
              ],
            },
            'claims': [
              {
                'path': ['credentialSubject', 'family_name'],
              },
            ],
          },
        ],
      },
    })}.c2lnbmF0dXJl';

/// The profile, credentials and language the pick page reads, holding
/// [credentials].
(_MockProfileCubit, _MockCredentialsCubit, _MockLangCubit) _cubits(
  List<CredentialModel> credentials,
) {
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
  final profileCubit = _MockProfileCubit();
  when(() => profileCubit.state).thenReturn(_FakeProfileState(profileModel));

  final credentialsCubit = _MockCredentialsCubit();
  when(() => credentialsCubit.state).thenReturn(
    CredentialsState(status: CredentialsStatus.idle, credentials: credentials),
  );

  final langCubit = _MockLangCubit();
  when(() => langCubit.state).thenReturn(
    const LangState(locale: Locale('en'), languageType: LanguageType.phone),
  );
  return (profileCubit, credentialsCubit, langCubit);
}

/// The pick page for the request object [requestJwt], with [credentials]
/// in the wallet.
Widget _pickPage(String requestJwt, List<CredentialModel> credentials) {
  final (profileCubit, credentialsCubit, langCubit) = _cubits(credentials);
  final requestObject = CredentialModel(
    id: 'id',
    image: 'image',
    credentialPreview: Credential.dummy(),
    shareLink: 'shareLink',
    data: const {},
    jwt: requestJwt,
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
        credential: requestObject,
        issuer: Issuer.emptyIssuer('openid4vc-hub.com'),
        inputDescriptorIndex: 0,
        credentialsToBePresented: const [],
      ),
    ),
  );
}

void main() {
  setUpAll(loadAppFonts);

  group('DcqlQueryOfferPickView with a QES approval request', () {
    Widget buildSubject(String qesApproval) =>
        _pickPage(_qesRequestObject(qesApproval), [_qesAttestation()]);

    for (final device in phoneScreenSizes) {
      testWidgets('goes straight to the signature request without an href on '
          '${device.name}', (tester) async {
        await tester.binding.setSurfaceSize(device.size);
        tester.view.devicePixelRatio = device.devicePixelRatio;
        addTearDown(() async {
          tester.view.resetDevicePixelRatio();
          await tester.binding.setSurfaceSize(null);
        });

        await tester.pumpWidget(buildSubject(_sandboxQesApproval));
        await tester.pumpAndSettle();

        // The sandbox request names its document without an href: there is
        // nothing to read, so the signature request comes first.
        expect(find.byType(QesDocumentsReview), findsNothing);
        expect(find.byType(QesApprovalCard), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (widget) => widget is MyElevatedButton && widget.text == 'Sign',
          ),
          findsOneWidget,
        );

        await expectLater(
          find.byType(DcqlQueryOfferPickView),
          matchesGoldenFile(
            'goldens/qes_consent_screen/qes_consent_screen_${device.name}.png',
          ),
        );
      });
    }

    testWidgets('shows the documents, then the signature request, when the '
        'request gives an href', (tester) async {
      await tester.pumpWidget(buildSubject(_qesApprovalWithHref));
      await tester.pumpAndSettle();

      expect(find.byType(QesDocumentsReview), findsOneWidget);
      expect(find.byType(QesApprovalCard), findsNothing);

      await tester.tap(find.byType(MyElevatedButton));
      await tester.pumpAndSettle();

      expect(find.byType(QesDocumentsReview), findsNothing);
      expect(find.byType(QesApprovalCard), findsOneWidget);
    });
  });

  group('DcqlQueryOfferPickView with a vp+jwt request', () {
    late CredentialModel eaa;

    setUpAll(() async {
      final data = vcJwtCredentialData(await signTestVcJwt(vcdm2Credential()));
      eaa = CredentialModel.fromJson({
        ...data,
        'credentialPreview': data,
        'format': 'vc+jwt',
      });
    });

    testWidgets('lists every attribute of the vc+jwt, not only the ones the '
        'request asks for', (tester) async {
      await tester.pumpWidget(_pickPage(_vpJwtRequestObject(), [eaa]));
      await tester.pumpAndSettle();

      for (final text in ['family_name', 'Doe', 'given_name', 'Jane']) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
    });
  });
}
