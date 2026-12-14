import 'package:altme/app/app.dart';
import 'package:altme/oidc4vc/widget/verifier_connect_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/helpers.dart';

void main() {
  group('VerifierConnectDialog', () {
    testWidgets(
      'an unverified verifier with a purpose fits an iPhone SE screen: '
      'the user scrolls to Cancel, which declines',
      (WidgetTester tester) async {
        // iPhone SE (2nd and 3rd generation): 375 x 667 logical pixels.
        tester.view
          ..physicalSize = const Size(750, 1334)
          ..devicePixelRatio = 2;
        addTearDown(tester.view.reset);

        bool? accepted;
        await tester.pumpApp(
          Builder(
            builder: (context) {
              return ElevatedButton(
                onPressed: () async {
                  accepted = await VerifierConnectDialog.show(
                    context: context,
                    verifierName: 'Verifier of a long organisation name',
                    isTrusted: false,
                    purpose:
                        'Check your age and your nationality before '
                        'opening an account',
                  );
                },
                child: const Text('Show Dialog'),
              );
            },
          ),
        );

        await tester.tap(find.text('Show Dialog'));
        await tester.pumpAndSettle();

        final dialog = find
            .descendant(
              of: find.byType(Dialog),
              matching: find.byType(Material),
            )
            .first;
        // Not trusted: Cancel is the call to action.
        final cancel = find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(MyElevatedButton),
        );

        await tester.ensureVisible(cancel);
        await tester.pumpAndSettle();

        final dialogRect = tester.getRect(dialog);
        final cancelRect = tester.getRect(cancel);
        expect(cancelRect.top, greaterThanOrEqualTo(dialogRect.top));
        expect(cancelRect.bottom, lessThanOrEqualTo(dialogRect.bottom));

        await tester.tap(cancel);
        await tester.pumpAndSettle();

        expect(find.byType(VerifierConnectDialog), findsNothing);
        expect(accepted, isFalse);
      },
    );
  });
}
