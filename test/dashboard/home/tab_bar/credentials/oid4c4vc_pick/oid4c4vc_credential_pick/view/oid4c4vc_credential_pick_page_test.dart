import 'package:altme/app/app.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:oidc4vc/oidc4vc.dart';

import '../../../../../../../helpers/helpers.dart';

class _MockQRCodeScanCubit extends MockCubit<QRCodeScanState>
    implements QRCodeScanCubit {}

void main() {
  late _MockQRCodeScanCubit qrCodeScanCubit;

  setUp(() {
    qrCodeScanCubit = _MockQRCodeScanCubit();
    when(() => qrCodeScanCubit.state).thenReturn(const QRCodeScanState());
  });

  Future<void> pumpView(
    WidgetTester tester, {
    String? issuerLogoUri,
    bool isTrusted = true,
  }) async {
    await tester.pumpApp(
      BlocProvider<QRCodeScanCubit>.value(
        value: qrCodeScanCubit,
        child: BlocProvider(
          create: (_) => Oidc4vcCredentialPickCubit(itemCount: 0),
          child: Oidc4vcCredentialPickView(
            items: const [],
            issuerName: 'Issuer Name',
            issuerLogoUri: issuerLogoUri,
            isTrusted: isTrusted,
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
      ),
    );
    await tester.pump();
  }

  group('Oidc4vcCredentialPickView', () {
    testWidgets('titles the screen, closes with a cross and accepts', (
      tester,
    ) async {
      await pumpView(tester);

      expect(find.text('Select credentials'), findsOneWidget);
      expect(find.text('Available credentials'), findsOneWidget);
      expect(find.byTooltip('Close'), findsOneWidget);
      expect(find.byType(WhiteCloseButton), findsNothing);
      final accept = find.byWidgetPredicate(
        (widget) => widget is MyElevatedButton && widget.text == 'Accept',
      );
      expect(accept, findsOneWidget);
      // Nothing picked, nothing to accept.
      expect(tester.widget<MyElevatedButton>(accept).onPressed, isNull);
    });

    testWidgets('names the issuer in an "Issued by" card, its logo at the '
        'start', (tester) async {
      await pumpView(tester, issuerLogoUri: 'https://issuer.example/logo.png');

      final card = find.byType(EntityCard);
      expect(
        find.descendant(of: card, matching: find.text('Issued by')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('Issuer Name')),
        findsOneWidget,
      );
      final logo = find.byType(CachedImageFromNetwork);
      expect(
        tester.widget<CachedImageFromNetwork>(logo).url,
        'https://issuer.example/logo.png',
      );
      expect(
        tester.getRect(logo).right,
        lessThan(tester.getTopLeft(find.text('Issuer Name')).dx),
      );
    });

    testWidgets('shows no logo when the issuer has none', (tester) async {
      await pumpView(tester);

      expect(find.byType(CachedImageFromNetwork), findsNothing);
      expect(find.text('Issuer Name'), findsOneWidget);
    });

    testWidgets('marks a trusted issuer', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpView(tester);

      expect(find.bySemanticsLabel('Trusted issuer'), findsOneWidget);
      expect(
        tester.widget<TrustedMark>(find.byType(TrustedMark)).isTrusted,
        isTrue,
      );
      handle.dispose();
    });

    testWidgets('warns about an issuer it could not verify', (tester) async {
      await pumpView(tester, isTrusted: false);

      expect(
        tester.widget<TrustedMark>(find.byType(TrustedMark)).isTrusted,
        isFalse,
      );
      expect(
        find.text('The identity of this issuer could not be verified.'),
        findsOneWidget,
      );
    });
  });
}
