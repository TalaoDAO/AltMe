import 'package:altme/app/app.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/helpers.dart';

void main() {
  Future<void> pumpBadge(
    WidgetTester tester,
    CredentialStatus? status, {
    bool small = false,
  }) => tester.pumpApp(
    Scaffold(
      body: CredentialValidityBadge(credentialStatus: status, small: small),
    ),
  );

  Color dotColor(WidgetTester tester) {
    final dot = tester.widget<Container>(
      find.descendant(
        of: find.byType(CredentialValidityBadge),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Container &&
              (widget.decoration as BoxDecoration?)?.shape == BoxShape.circle,
        ),
      ),
    );
    return (dot.decoration! as BoxDecoration).color!;
  }

  group('CredentialValidityBadge', () {
    for (final status in [CredentialStatus.active, CredentialStatus.noStatus]) {
      testWidgets('shows a green valid dot when ${status.name}', (
        tester,
      ) async {
        await pumpBadge(tester, status);

        expect(find.text('Card is valid'), findsOneWidget);
        expect(dotColor(tester), Colors.green);
      });
    }

    for (final status in [
      CredentialStatus.expired,
      CredentialStatus.invalidStatus,
      CredentialStatus.invalidSignature,
      CredentialStatus.statusListInvalidSignature,
    ]) {
      testWidgets('shows a red invalid dot when ${status.name}', (
        tester,
      ) async {
        await pumpBadge(tester, status);

        expect(find.text('Card is invalid'), findsOneWidget);
        final context = tester.element(find.byType(CredentialValidityBadge));
        expect(dotColor(tester), Theme.of(context).colorScheme.error);
      });
    }

    for (final status in [
      null,
      CredentialStatus.pending,
      CredentialStatus.unknown,
    ]) {
      testWidgets('shows nothing when the status is ${status?.name}', (
        tester,
      ) async {
        await pumpBadge(tester, status);

        expect(find.text('Card is valid'), findsNothing);
        expect(find.text('Card is invalid'), findsNothing);
      });
    }

    testWidgets('the small badge is the dot alone, labelled for screen readers', (
      tester,
    ) async {
      await pumpBadge(tester, CredentialStatus.expired, small: true);

      expect(find.text('Card is invalid'), findsNothing);
      expect(find.bySemanticsLabel('Card is invalid'), findsOneWidget);
      final context = tester.element(find.byType(CredentialValidityBadge));
      expect(dotColor(tester), Theme.of(context).colorScheme.error);
    });
  });
}
