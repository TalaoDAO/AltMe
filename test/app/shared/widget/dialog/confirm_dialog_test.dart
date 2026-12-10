import 'package:altme/app/app.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/helpers.dart';

void main() {
  group('ConfirmDialog Widget Tests', () {
    testWidgets('renders ConfirmDialog with title', (
      WidgetTester tester,
    ) async {
      const title = 'Test Title';

      await tester.pumpApp(const ConfirmDialog(title: title));

      expect(find.text(title), findsOneWidget);
    });

    testWidgets('renders ConfirmDialog with subtitle', (
      WidgetTester tester,
    ) async {
      const title = 'Test Title';
      const subtitle = 'Test Subtitle';

      await tester.pumpApp(
        const ConfirmDialog(title: title, subtitle: subtitle),
      );

      expect(find.text(title), findsOneWidget);
      expect(find.text(subtitle), findsOneWidget);
    });

    testWidgets('renders ConfirmDialog with yes and no buttons', (
      WidgetTester tester,
    ) async {
      const title = 'Test Title';
      const yesText = 'Yes';
      const noText = 'No';

      await tester.pumpApp(
        const ConfirmDialog(title: title, yes: yesText, no: noText),
      );

      expect(find.text(yesText.toUpperCase()), findsOneWidget);
      expect(find.text(noText.toUpperCase()), findsOneWidget);
    });

    testWidgets('clicking no button closes the dialog with false', (
      WidgetTester tester,
    ) async {
      const title = 'Test Title';
      const noText = 'No';

      await tester.pumpApp(
        Builder(
          builder: (context) {
            return ElevatedButton(
              onPressed: () {
                showDialog<void>(
                  context: context,
                  builder: (_) => const ConfirmDialog(title: title, no: noText),
                );
              },
              child: const Text('Show Dialog'),
            );
          },
        ),
      );

      await tester.tap(find.text('Show Dialog'));
      await tester.pumpAndSettle();

      expect(find.text(title), findsOneWidget);
      expect(find.text(noText.toUpperCase()), findsOneWidget);

      await tester.tap(
        find.widgetWithText(MyOutlinedButton, noText.toUpperCase()),
      );
      await tester.pumpAndSettle();

      expect(find.text(title), findsNothing);
    });

    testWidgets('clicking yes button closes the dialog with true', (
      WidgetTester tester,
    ) async {
      const title = 'Test Title';
      const yesText = 'Yes';
      bool? result;

      await tester.pumpApp(
        Builder(
          builder: (context) {
            return ElevatedButton(
              onPressed: () async {
                result = await showDialog<bool>(
                  context: context,
                  builder: (_) =>
                      const ConfirmDialog(title: title, yes: yesText),
                );
              },
              child: const Text('Show Dialog'),
            );
          },
        ),
      );

      await tester.tap(find.text('Show Dialog'));
      await tester.pumpAndSettle();

      expect(find.text(title), findsOneWidget);
      expect(find.text(yesText.toUpperCase()), findsOneWidget);

      await tester.tap(
        find.widgetWithText(MyElevatedButton, yesText.toUpperCase()),
      );
      await tester.pumpAndSettle();

      expect(find.text(title), findsNothing);
      expect(result, isTrue);
    });

    testWidgets(
      'ConfirmDialog shows only yes button when showNoButton is false',
      (WidgetTester tester) async {
        const title = 'Test Title';
        const yesText = 'Yes';
        const noText = 'No';

        await tester.pumpApp(
          const ConfirmDialog(
            title: title,
            yes: yesText,
            no: noText,
            showNoButton: false,
          ),
        );

        expect(find.text(yesText.toUpperCase()), findsOneWidget);
        expect(find.text(noText.toUpperCase()), findsNothing);
      },
    );

    group('on a small screen', () {
      testWidgets('scrolls to the buttons, which stay inside the dialog', (
        WidgetTester tester,
      ) async {
        // iPhone SE (1st generation): 320 x 568 logical pixels.
        tester.view
          ..physicalSize = const Size(640, 1136)
          ..devicePixelRatio = 2;
        addTearDown(tester.view.reset);

        const title = 'Test Title';
        const yesText = 'Yes';
        const noText = 'No';
        final longText = List.filled(12, 'A long consent text.').join(' ');
        bool? result;

        await tester.pumpApp(
          Builder(
            builder: (context) {
              return ElevatedButton(
                onPressed: () async {
                  result = await showDialog<bool>(
                    context: context,
                    builder: (_) => ConfirmDialog(
                      title: title,
                      subtitle: longText,
                      content: Text(longText),
                      yes: yesText,
                      no: noText,
                    ),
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
        final yesButton = find.widgetWithText(
          MyElevatedButton,
          yesText.toUpperCase(),
        );
        final noButton = find.widgetWithText(
          MyOutlinedButton,
          noText.toUpperCase(),
        );

        // The text is taller than the dialog: the buttons start below its
        // bottom edge.
        expect(
          tester.getRect(yesButton).bottom,
          greaterThan(tester.getRect(dialog).bottom),
        );

        await tester.ensureVisible(yesButton);
        await tester.pumpAndSettle();

        final dialogRect = tester.getRect(dialog);
        for (final button in [yesButton, noButton]) {
          final buttonRect = tester.getRect(button);
          expect(buttonRect.top, greaterThanOrEqualTo(dialogRect.top));
          expect(buttonRect.bottom, lessThanOrEqualTo(dialogRect.bottom));
        }

        await tester.tap(yesButton);
        await tester.pumpAndSettle();

        expect(find.text(title), findsNothing);
        expect(result, isTrue);
      });
    });
  });
}
