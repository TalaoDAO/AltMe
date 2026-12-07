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

  Future<void> pumpView(WidgetTester tester, {String? issuerLogoUri}) async {
    await tester.pumpApp(
      BlocProvider<QRCodeScanCubit>.value(
        value: qrCodeScanCubit,
        child: BlocProvider(
          create: (_) => Oidc4vcCredentialPickCubit(),
          child: Oidc4vcCredentialPickView(
            items: const [],
            issuerName: 'Issuer Name',
            issuerLogoUri: issuerLogoUri,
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
      ),
    );
    await tester.pump();
  }

  group('Oidc4vcCredentialPickView', () {
    testWidgets('shows the issuer logo above the issuer name when there is '
        'one', (tester) async {
      await pumpView(tester, issuerLogoUri: 'https://issuer.example/logo.png');

      final logo = find.byType(CachedImageFromNetwork);
      expect(logo, findsOneWidget);
      expect(
        tester.widget<CachedImageFromNetwork>(logo).url,
        'https://issuer.example/logo.png',
      );
      expect(find.text('Issuer Name'), findsOneWidget);
      expect(
        tester.getTopLeft(logo).dy,
        lessThan(tester.getTopLeft(find.text('Issuer Name')).dy),
      );
    });

    testWidgets('shows no logo when the issuer has none', (tester) async {
      await pumpView(tester);

      expect(find.byType(CachedImageFromNetwork), findsNothing);
      expect(find.text('Issuer Name'), findsOneWidget);
    });
  });
}
