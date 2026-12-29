import 'dart:convert';

import 'package:altme/app/app.dart';
import 'package:altme/app/shared/enum/type/language_type.dart';
import 'package:altme/chat_room/chat_room.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/dashboard/home/tab_bar/credentials/widgets/credential_summary_card.dart';
import 'package:altme/lang/cubit/lang_cubit.dart';
import 'package:altme/lang/cubit/lang_state.dart';
import 'package:altme/mdoc_proximity/mdoc_proximity.dart';
import 'package:altme/oidc4vc/widget/claim_rows.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mdoc_proximity/mdoc_proximity.dart';
import 'package:mocktail/mocktail.dart';
import 'package:network_image_mock/network_image_mock.dart';
import 'package:oidc4vc/oidc4vc.dart';
import 'package:trusted_list/trusted_list.dart';

import '../helpers/helpers.dart';
import 'support/reader_test_pki.dart' as pki;

const _noTrustAnchor =
    'certificate chain validation failed: IACA certificate error: no valid '
    'trust anchor found';
const _digestMismatch =
    'issuer authentication failed: a disclosed element does not match its '
    'digest in the MSO';

class _MockProfileCubit extends MockCubit<ProfileState>
    implements ProfileCubit {}

class _MockLangCubit extends MockCubit<LangState> implements LangCubit {}

class _MockProfileModel extends Mock implements ProfileModel {}

class _FakeProfileState extends Fake implements ProfileState {
  _FakeProfileState(this.model);

  @override
  final ProfileModel model;
}

void main() {
  late _MockProfileCubit profileCubit;
  late _MockLangCubit langCubit;
  late _MockProfileModel profileModel;

  setUp(() {
    profileModel = _MockProfileModel();
    when(() => profileModel.trustedList).thenReturn(null);
    when(() => profileModel.isDeveloperMode).thenReturn(false);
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
    profileCubit = _MockProfileCubit();
    when(() => profileCubit.state).thenReturn(_FakeProfileState(profileModel));
    langCubit = _MockLangCubit();
    when(() => langCubit.state).thenReturn(
      const LangState(locale: Locale('en'), languageType: LanguageType.phone),
    );
  });

  const trusted = ReaderDocument(
    docType: 'org.iso.18013.5.1.mDL',
    nameSpaces: {
      'org.iso.18013.5.1': {'family_name': 'DOE'},
    },
  );
  const untrusted = ReaderDocument(
    docType: eudiPidDocType,
    nameSpaces: {
      eudiPidDocType: {'family_name': 'ROE'},
    },
    issuerTrustErrors: [_noTrustAnchor],
  );

  Future<void> pump(
    WidgetTester tester,
    ReaderResult result, {
    IssuerMetadataFetcher? fetchIssuerMetadata,
    Map<String, dynamic>? credentialMetadata,
    Locale locale = const Locale('en'),
  }) async {
    tester.view
      ..physicalSize = const Size(1080, 2400)
      ..devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpApp(
      MultiBlocProvider(
        providers: [
          BlocProvider<ProfileCubit>.value(value: profileCubit),
          BlocProvider<LangCubit>.value(value: langCubit),
        ],
        child: Builder(
          builder: (context) => Localizations.override(
            context: context,
            locale: locale,
            child: Scaffold(
              body: MdocReaderResultView(
                result: result,
                fetchIssuerMetadata:
                    fetchIssuerMetadata ??
                    (url) async => throw Exception('none'),
                credentialMetadata: credentialMetadata,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The mark beside the issuer's name, by the words screen readers hear.
  Finder trustMark(String label) => find.byWidgetPredicate(
    (widget) => widget is TrustedMark && widget.label == label,
  );

  group('MdocReaderResultView', () {
    testWidgets('shows a document of a trusted issuer as verified', (
      tester,
    ) async {
      await pump(tester, const ReaderResult(documents: [trusted]));

      expect(trustMark('Trusted issuer'), findsOneWidget);
      expect(trustMark('Issuer not verified'), findsNothing);
      expect(
        find.text('Issuer and device signatures verified'),
        findsOneWidget,
      );
      expect(find.textContaining('DOE'), findsOneWidget);
      expect(find.text('Not verified'), findsNothing);
    });

    testWidgets('shows a document of an untrusted issuer with its elements '
        'and marks the issuer as not trusted', (tester) async {
      await pump(tester, const ReaderResult(documents: [untrusted]));

      expect(trustMark('Issuer not verified'), findsOneWidget);
      expect(
        find.text('The identity of this issuer could not be verified.'),
        findsOneWidget,
      );
      expect(trustMark('Trusted issuer'), findsNothing);
      // The failed certificate checks are for developers only.
      expect(find.text(_noTrustAnchor), findsNothing);
      expect(find.textContaining('ROE'), findsOneWidget);
      // The document was read: it is not among those that failed.
      expect(find.text('Not verified'), findsNothing);
    });

    testWidgets('says why the issuer is not trusted in developer mode', (
      tester,
    ) async {
      when(() => profileModel.isDeveloperMode).thenReturn(true);
      await pump(tester, const ReaderResult(documents: [untrusted]));

      expect(trustMark('Issuer not verified'), findsOneWidget);
      expect(
        find.text('The identity of this issuer could not be verified.'),
        findsOneWidget,
      );
      expect(find.text(_noTrustAnchor), findsOneWidget);
    });

    testWidgets('marks each document by its own issuer', (tester) async {
      await pump(tester, const ReaderResult(documents: [trusted, untrusted]));

      expect(trustMark('Trusted issuer'), findsOneWidget);
      expect(trustMark('Issuer not verified'), findsOneWidget);
      expect(find.textContaining('DOE'), findsOneWidget);
      expect(find.textContaining('ROE'), findsOneWidget);
    });

    testWidgets('still lists a failed document under not verified', (
      tester,
    ) async {
      await pump(
        tester,
        const ReaderResult(
          documents: [untrusted],
          failedDocTypes: ['org.iso.18013.5.1.mDL'],
          documentErrors: {
            'org.iso.18013.5.1.mDL': [_digestMismatch],
          },
        ),
      );

      expect(find.text('Not verified'), findsOneWidget);
      expect(find.text('org.iso.18013.5.1.mDL'), findsOneWidget);
      expect(find.text(_digestMismatch), findsOneWidget);
      expect(trustMark('Issuer not verified'), findsOneWidget);
    });

    testWidgets('shows a document as the presentation screens do: its '
        'summary card, then its elements as rows', (tester) async {
      await pump(tester, const ReaderResult(documents: [trusted]));

      expect(find.byType(CredentialSummaryCard), findsOneWidget);
      expect(find.text('Data received'), findsOneWidget);
      expect(find.byType(ClaimRows), findsOneWidget);
      expect(find.byType(CredentialDisplay), findsOneWidget);
      // The name is on the card and beside its thumbnail.
      expect(find.text('mDL'), findsNWidgets(2));
      expect(find.textContaining('Family Name'), findsOneWidget);
    });

    testWidgets('shows the portrait, framed, in place of the card and not '
        'among the elements', (tester) async {
      await pump(
        tester,
        ReaderResult(
          documents: [
            ReaderDocument(
              docType: 'org.iso.18013.5.1.mDL',
              nameSpaces: {
                'org.iso.18013.5.1': {'family_name': 'DOE', 'portrait': _png},
              },
            ),
          ],
        ),
      );

      expect(find.textContaining('DOE'), findsOneWidget);
      final portrait = find.byKey(const Key('credential_portrait'));
      expect(portrait, findsOneWidget);
      expect(find.byType(CredentialSummaryCard), findsNothing);
      // Framed and raised.
      final frame = tester.widget<Material>(
        find.ancestor(of: portrait, matching: find.byType(Material)).first,
      );
      expect(frame.elevation, greaterThan(0));
      expect((frame.shape! as RoundedRectangleBorder).side.width, 2);
      // Not a row of the data.
      expect(find.text('Portrait'), findsNothing);
      expect(find.byKey(const Key('claim_image')), findsNothing);
    });

    testWidgets('without a portrait, shows the card', (tester) async {
      await pump(tester, const ReaderResult(documents: [trusted]));

      expect(find.byKey(const Key('credential_portrait')), findsNothing);
      expect(find.byType(CredentialSummaryCard), findsOneWidget);
    });

    testWidgets('shows the portrait full screen on tap, until closed', (
      tester,
    ) async {
      await pump(
        tester,
        ReaderResult(
          documents: [
            ReaderDocument(
              docType: 'org.iso.18013.5.1.mDL',
              nameSpaces: {
                'org.iso.18013.5.1': {
                  'family_name': 'DOE',
                  'portrait': base64.decode(_validPng),
                },
              },
            ),
          ],
        ),
      );

      // The viewer's loading indicator spins until the image decodes, so
      // pump through the route transition rather than settling.
      await tester.tap(find.byKey(const Key('credential_portrait')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(PhotoViewer), findsOneWidget);

      await tester.tap(find.byType(CloseButton));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(PhotoViewer), findsNothing);
      expect(find.byKey(const Key('credential_portrait')), findsOneWidget);
    });

    group('reader request metadata', () {
      const diploma = ReaderDocument(
        docType: _diplomaDocType,
        nameSpaces: {
          _diplomaDocType: {'family_name': 'DOE', 'given_name': 'Jane'},
        },
      );

      testWidgets('labels the elements and names the card in French', (
        tester,
      ) async {
        await pump(
          tester,
          const ReaderResult(documents: [diploma]),
          credentialMetadata: _diplomaMetadata(),
          locale: const Locale('fr'),
        );

        expect(
          find.text('Attestation de réussite au diplôme'),
          findsNWidgets(2),
        );
        expect(find.textContaining('Nom'), findsOneWidget);
        expect(find.textContaining('Prénom'), findsOneWidget);
        expect(find.textContaining('Family Name'), findsNothing);
      });

      testWidgets('labels the elements and names the card in English', (
        tester,
      ) async {
        await pump(
          tester,
          const ReaderResult(documents: [diploma]),
          credentialMetadata: _diplomaMetadata(),
        );

        expect(find.text('Certificate of degree completion'), findsNWidgets(2));
        expect(find.textContaining('Family name'), findsOneWidget);
        expect(find.textContaining('Given name'), findsOneWidget);
      });

      testWidgets('wins over the issuer metadata', (tester) async {
        var fetched = false;
        await pump(
          tester,
          ReaderResult(
            documents: [
              ReaderDocument(
                docType: _diplomaDocType,
                nameSpaces: diploma.nameSpaces,
                issuerCertificateChain: [base64.decode(pki.testDs)],
              ),
            ],
          ),
          credentialMetadata: _diplomaMetadata(),
          fetchIssuerMetadata: (url) async {
            fetched = true;
            return OpenIdConfiguration.fromJson(
              _decoded(const {
                'credential_issuer': 'https://issuer.example/diploma',
                'credential_configurations_supported': {
                  'diploma': {
                    'format': 'mso_mdoc',
                    'doctype': _diplomaDocType,
                    'credential_metadata': {
                      'display': [
                        {'name': 'Issuer diploma', 'locale': 'en'},
                      ],
                      'claims': [
                        {
                          'path': [_diplomaDocType, 'family_name'],
                          'display': [
                            {'name': 'Surname', 'locale': 'en'},
                          ],
                        },
                      ],
                    },
                  },
                },
              }),
            );
          },
        );
        await tester.pump();

        expect(fetched, isTrue);
        expect(find.text('Certificate of degree completion'), findsNWidgets(2));
        expect(find.textContaining('Family name'), findsOneWidget);
        expect(find.textContaining('Surname'), findsNothing);
      });

      testWidgets('without metadata for the document type, labels the '
          'elements from their identifiers', (tester) async {
        await pump(
          tester,
          const ReaderResult(documents: [diploma]),
          credentialMetadata: {'org.example.other.1': _diplomaMetadata()},
        );

        expect(find.text(_diplomaDocType), findsNWidgets(2));
        expect(find.textContaining('Family Name'), findsOneWidget);
        expect(find.textContaining('Given Name'), findsOneWidget);
      });
    });

    group('issuer', () {
      // Signed by an IACA whose chain fails the ISO/IEC 18013-5 profile.
      final signedDocument = ReaderDocument(
        docType: 'org.iso.18013.5.1.mDL',
        nameSpaces: const {
          'org.iso.18013.5.1': {'family_name': 'DOE'},
        },
        issuerTrustErrors: const [_noCrlDistributionPoint],
        issuerCertificateChain: [base64.decode(pki.testDs)],
      );

      void listIaca() => when(() => profileModel.trustedList).thenReturn(
        TrustedList(
          ecosystem: 'test',
          lastUpdated: '2026-10-27',
          entities: [
            TrustedEntity(
              id: 'https://hub.example/',
              type: TrustedEntityType.issuer,
              rootCertificates: const [pki.testIaca],
              vcTypes: const ['org.iso.18013.5.1.mDL'],
            ),
          ],
        ),
      );

      testWidgets('is trusted when the trusted list vouches for it, '
          'whatever the certificate profile says', (tester) async {
        listIaca();
        await pump(tester, ReaderResult(documents: [signedDocument]));

        expect(trustMark('Trusted issuer'), findsOneWidget);
        expect(trustMark('Issuer not verified'), findsNothing);
        expect(find.text(_noCrlDistributionPoint), findsNothing);
      });

      testWidgets('shows the logo of its metadata before its name, the mark '
          'at the end', (tester) async {
        listIaca();
        await mockNetworkImagesFor(() async {
          await pump(
            tester,
            ReaderResult(documents: [signedDocument]),
            fetchIssuerMetadata: (url) async =>
                OpenIdConfiguration.fromJson(const {
                  'credential_issuer': 'https://issuer.example/mdl',
                  'display': [
                    {
                      'name': 'Example Issuer',
                      'logo': {'uri': 'https://issuer.example/logo.png'},
                    },
                  ],
                }),
          );
          await tester.pump();

          final logo = tester.widget<CachedImageFromNetwork>(
            find.byType(CachedImageFromNetwork),
          );
          expect(logo.url, 'https://issuer.example/logo.png');
          expect(find.text('Example Issuer'), findsOneWidget);
          expect(find.text('Issued by'), findsOneWidget);
          final logoRect = tester.getRect(find.byType(CachedImageFromNetwork));
          final name = tester.getRect(find.text('Example Issuer'));
          expect(logoRect.right, lessThan(name.left));
          expect(
            name.right,
            lessThanOrEqualTo(tester.getTopLeft(find.byType(TrustedMark)).dx),
          );
        });
      });

      testWidgets('shows the card and the element names of the credential '
          'configuration of its document type', (tester) async {
        listIaca();
        await pump(
          tester,
          ReaderResult(documents: [signedDocument]),
          // Decoded, as metadata from the network: untyped lists and maps.
          fetchIssuerMetadata: (url) async => OpenIdConfiguration.fromJson(
            _decoded(const {
              'credential_issuer': 'https://issuer.example/mdl',
              'credential_configurations_supported': {
                'mdl': {
                  'format': 'mso_mdoc',
                  'doctype': 'org.iso.18013.5.1.mDL',
                  'credential_metadata': {
                    'display': [
                      {'name': 'Permis de conduire', 'locale': 'fr'},
                      {'name': 'Driving licence', 'locale': 'en'},
                    ],
                    'claims': [
                      {
                        'path': ['org.iso.18013.5.1', 'family_name'],
                        'display': [
                          {'name': 'Nom', 'locale': 'fr'},
                          {'name': 'Surname', 'locale': 'en'},
                        ],
                      },
                    ],
                  },
                },
              },
            }),
          ),
        );
        await tester.pump();

        expect(find.text('Driving licence'), findsNWidgets(2));
        expect(find.text('mDL'), findsNothing);
        expect(find.textContaining('Surname'), findsOneWidget);
        expect(find.textContaining('Family Name'), findsNothing);
      });

      testWidgets('shows no logo when no metadata is found', (tester) async {
        await pump(tester, ReaderResult(documents: [signedDocument]));
        await tester.pump();

        expect(find.byType(CachedImageFromNetwork), findsNothing);
        expect(trustMark('Issuer not verified'), findsOneWidget);
        expect(find.text(_noCrlDistributionPoint), findsNothing);
      });
    });
  });
}

const _diplomaDocType = 'com.bcdiploma.attestation-reussite-diplome.1';

/// The `credential_metadata` of the diploma reader request, as the backend
/// configuration sends it.
Map<String, dynamic> _diplomaMetadata() => _decoded(const {
  _diplomaDocType: {
    'display': [
      {
        'name': 'Attestation de réussite au diplôme',
        'locale': 'fr-FR',
        'background_color': '#003399',
        'text_color': '#FFFFFF',
      },
      {
        'name': 'Certificate of degree completion',
        'locale': 'en-US',
        'background_color': '#003399',
        'text_color': '#FFFFFF',
      },
    ],
    'claims': [
      {
        'path': [_diplomaDocType, 'family_name'],
        'display': [
          {'name': 'Nom', 'locale': 'fr-FR'},
          {'name': 'Family name', 'locale': 'en-US'},
        ],
      },
      {
        'path': [_diplomaDocType, 'given_name'],
        'display': [
          {'name': 'Prénom', 'locale': 'fr-FR'},
          {'name': 'Given name', 'locale': 'en-US'},
        ],
      },
    ],
  },
});

Map<String, dynamic> _decoded(Map<String, dynamic> json) =>
    jsonDecode(jsonEncode(json)) as Map<String, dynamic>;

// A PNG signature followed by padding: enough to be taken for an image.
final _png = <int>[0x89, 0x50, 0x4e, 0x47, ...List.filled(16, 0)];

// A 1x1 PNG that decodes, for a portrait that can be tapped.
const _validPng =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
    '60e6kgAAAABJRU5ErkJggg==';

const _noCrlDistributionPoint =
    'certificate chain validation failed: IACA certificate error: '
    'CrlDistributionPoints: required extension not found';
