import 'package:altme/app/shared/widget/markdown_body.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/helpers.dart';

void main() {
  group('MarkdownBody', () {
    testWidgets('renders the markdown text', (tester) async {
      await tester.pumpApp(
        const Scaffold(body: MarkdownBody(data: 'Hello **world**')),
      );

      expect(find.textContaining('Hello', findRichText: true), findsOneWidget);
    });

    testWidgets('paints links in blue', (tester) async {
      await tester.pumpApp(
        const Scaffold(body: MarkdownBody(data: '[Altme](https://altme.io)')),
      );

      final richText = tester.widget<RichText>(
        find.textContaining('Altme', findRichText: true),
      );
      final linkColors = <Color?>[];
      richText.text.visitChildren((span) {
        if (span is TextSpan && span.text == 'Altme') {
          linkColors.add(span.style?.color);
        }
        return true;
      });

      expect(linkColors, contains(Colors.blue));
    });
  });
}
