import 'package:altme/app/app.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Widget makeTestableWidget() {
    return MaterialApp(
      home: CredentialField(
        key: GlobalKey(),
        value: 'value',
        title: 'title',
        showVertically: true,
      ),
    );
  }

  Widget makeTestableWidgetWithEmptyValue() {
    return MaterialApp(
      home: CredentialField(
        key: GlobalKey(),
        value: '',
        title: 'title',
        showVertically: true,
      ),
    );
  }

  group('CredentialField widget', () {
    testWidgets('verify widget exist in tree', (WidgetTester tester) async {
      await tester.pumpWidget(makeTestableWidget());
      final result = find.byType(CredentialField);
      expect(result, findsOneWidget);
    });

    testWidgets('verify property is correct', (WidgetTester tester) async {
      await tester.pumpWidget(makeTestableWidget());
      final credentialFieldWidget = tester.widget<CredentialField>(
        find.byType(CredentialField),
      );
      expect(credentialFieldWidget.value, 'value');
      expect(credentialFieldWidget.title, 'title');
      expect(credentialFieldWidget.key, isA<GlobalKey>());
    });

    testWidgets('find sub widgets', (WidgetTester tester) async {
      await tester.pumpWidget(makeTestableWidget());
      final findHasDisplay = find.byType(HasDisplay);
      final findDisplayCredentialField = find.byType(DisplayCredentialField);
      expect(findHasDisplay, findsOneWidget);
      expect(findDisplayCredentialField, findsOneWidget);
    });

    testWidgets('verify DisplayCredentialField is gone when title is null', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(makeTestableWidgetWithEmptyValue());
      final findDisplayCredentialField = find.byType(DisplayCredentialField);
      expect(findDisplayCredentialField, findsNothing);
    });
  });

  group('CredentialField in a ClaimRowsScope', () {
    Future<void> pumpRow(WidgetTester tester, Widget field) =>
        tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: ClaimRowsCard(child: field)),
          ),
        );

    testWidgets('puts the title at the start and the value, bold, at the '
        'end', (tester) async {
      await pumpRow(
        tester,
        const CredentialField(
          title: 'Family name',
          value: 'Doe',
          showVertically: true,
        ),
      );

      final title = find.text('Family name');
      final value = find.text('Doe');
      expect(
        tester.getCenter(value).dx,
        greaterThan(tester.getCenter(title).dx),
      );
      expect(tester.getCenter(value).dy, tester.getCenter(title).dy);
      // find.text finds the EditableText inside the SelectableText.
      expect(
        tester.widget<EditableText>(value).style.fontWeight,
        FontWeight.w700,
      );
      expect(
        tester.widget<Text>(title).style?.fontWeight,
        isNot(FontWeight.w700),
      );
      expect(find.byType(Divider), findsOneWidget);
    });

    testWidgets('keeps a link tappable', (tester) async {
      await pumpRow(
        tester,
        const CredentialField(
          title: 'Website',
          value: 'https://example.com',
          showVertically: true,
          type: 'uri',
        ),
      );

      final text = tester.widget<SelectableText>(find.byType(SelectableText));
      expect(text.textSpan?.recognizer, isNotNull);
    });

    testWidgets('shows a picture in a 96 px box', (tester) async {
      await pumpRow(
        tester,
        const CredentialField(
          title: 'Portrait',
          value:
              'data:image/png;base64,'
              'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhf'
              'DwAChwGA60e6kgAAAABJRU5ErkJggg==',
          showVertically: true,
        ),
      );

      expect(find.byType(Image), findsOneWidget);
      expect(find.textContaining('data:image'), findsNothing);
      expect(
        tester.getSize(
          find
              .ancestor(of: find.byType(Image), matching: find.byType(SizedBox))
              .first,
        ),
        const Size(96, 96),
      );
    });

    testWidgets('under ClaimRowsScope.none, keeps the title above the value '
        'across the full width', (tester) async {
      const json = '{\n  "alg": "ES256",\n  "typ": "dc+sd-jwt"\n}';
      await pumpRow(
        tester,
        const ClaimRowsScope.none(
          child: CredentialField(
            title: 'Header',
            value: json,
            showVertically: true,
          ),
        ),
      );

      expect(find.byType(Divider), findsNothing);
      // One text, the title then the value below it, from the card's start.
      final text = find.textContaining(json, findRichText: true);
      expect(text, findsOneWidget);
      expect(find.textContaining('Header', findRichText: true), findsOneWidget);
      expect(tester.getTopLeft(text).dx, lessThan(50));
    });

    testWidgets('outside the scope, keeps the title above the value', (
      tester,
    ) async {
      await tester.pumpWidget(makeTestableWidget());

      expect(find.byType(Divider), findsNothing);
      expect(find.textContaining('title'), findsOneWidget);
    });
  });
}
