import 'package:altme/app/app.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Widget makeTestableWidget() {
    return MaterialApp(
      home: MarkdownPage(
        title: 'title',
        file: 'assets/notices/notices_en.md',
        key: GlobalKey(),
      ),
    );
  }

  testWidgets('MarkdownPage should load and display markdown content', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(makeTestableWidget());

    expect(find.byType(Spinner), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.byType(GptMarkdown), findsOneWidget);
    expect(
      find.textContaining(
        'The Altme wallet is an open source project under Apache 2.0 licence',
      ),
      findsOneWidget,
    );
  });

  testWidgets('MarkdownPage should handle loading errors', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MarkdownPage(title: 'Test', file: 'invalid_file.md'),
      ),
    );

    expect(find.byType(Spinner), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.byType(GptMarkdown), findsNothing);
  });
}
