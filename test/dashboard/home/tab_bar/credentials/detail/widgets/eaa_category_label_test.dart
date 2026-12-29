import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/oidc4vc/helper_function/vc_jwt_credential.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vc_data_model/vc_data_model.dart';

import '../../../../../../helpers/helpers.dart';
import '../../../../../../oidc4vc/support/vc_jwt_fixture.dart';

/// A stored `vc+jwt` (or a credential of [format]) of the given [type].
Future<CredentialModel> _credential(
  List<String> type, {
  String format = 'vc+jwt',
}) async {
  final data = vcJwtCredentialData(
    await signTestVcJwt(vcdm2Credential({'type': type})),
  );
  return CredentialModel.fromJson({
    ...data,
    'credentialPreview': data,
    'format': format,
  });
}

void main() {
  group('EaaCategoryLabel', () {
    Future<void> pump(WidgetTester tester, CredentialModel credential) => tester
        .pumpApp(Scaffold(body: EaaCategoryLabel(credentialModel: credential)));

    testWidgets('names a qualified EAA', (tester) async {
      final credential = await tester.runAsync(
        () => _credential(['VerifiableCredential', EaaCategory.qeaaType]),
      );
      await pump(tester, credential!);

      expect(
        find.text('Qualified electronic attestation of attributes (QEAA)'),
        findsOneWidget,
      );
    });

    testWidgets('names a PuB-EAA', (tester) async {
      final credential = await tester.runAsync(
        () => _credential(['VerifiableCredential', EaaCategory.pubEaaType]),
      );
      await pump(tester, credential!);

      expect(find.textContaining('(PuB-EAA)'), findsOneWidget);
    });

    testWidgets('shows nothing for another EAA', (tester) async {
      final credential = await tester.runAsync(
        () => _credential(['VerifiableCredential', 'ExampleEaaCredential']),
      );
      await pump(tester, credential!);

      expect(find.byType(Text), findsNothing);
    });

    testWidgets('shows nothing for another format', (tester) async {
      final credential = await tester.runAsync(
        () => _credential([
          'VerifiableCredential',
          EaaCategory.qeaaType,
        ], format: 'jwt_vc_json'),
      );
      await pump(tester, credential!);

      expect(find.byType(Text), findsNothing);
    });
  });
}
