import 'package:altme/chat_room/chat_room.dart';
import 'package:altme/oidc4vc/widget/claim_list.dart';
import 'package:altme/oidc4vc/widget/claim_rows.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/helpers.dart';

// A 1x1 PNG.
const _png =
    'data:image/png;base64,'
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
    '60e6kgAAAABJRU5ErkJggg==';

void main() {
  testWidgets('lists each label with its value at the end of the row', (
    tester,
  ) async {
    await tester.pumpApp(
      const ClaimRows(
        title: 'Data to be shared',
        claims: [
          ClaimEntry(label: 'Name', value: 'María'),
          ClaimEntry(label: 'Country', value: 'España'),
        ],
      ),
    );

    expect(find.text('Data to be shared'), findsOneWidget);
    expect(find.text('Name'), findsOneWidget);
    expect(find.text('María'), findsOneWidget);
    expect(find.byType(Divider), findsOneWidget);
    // The value is to the right of its label.
    expect(
      tester.getCenter(find.text('María')).dx,
      greaterThan(tester.getCenter(find.text('Name')).dx),
    );
  });

  testWidgets('indents a nested claim under its parent', (tester) async {
    await tester.pumpApp(
      const ClaimRows(
        claims: [
          ClaimEntry(label: 'Place of Birth', value: ''),
          ClaimEntry(label: 'Locality', value: 'Amarousio', depth: 1),
        ],
      ),
    );

    expect(
      tester.getTopLeft(find.text('Locality')).dx -
          tester.getTopLeft(find.text('Place of Birth')).dx,
      16,
    );
  });

  testWidgets('the label is regular and the value bold', (tester) async {
    await tester.pumpApp(
      const ClaimRows(
        claims: [ClaimEntry(label: 'Name', value: 'María')],
      ),
    );

    FontWeight? weight(String text) =>
        tester.widget<Text>(find.text(text)).style?.fontWeight;
    expect(weight('Name'), isNot(FontWeight.w700));
    expect(weight('María'), FontWeight.w700);
  });

  testWidgets('says the note under the label', (tester) async {
    await tester.pumpApp(
      const ClaimRows(
        claims: [
          ClaimEntry(
            label: 'Family name',
            value: 'DOE',
            note: 'Kept by the reader',
          ),
        ],
      ),
    );

    expect(
      tester.getTopLeft(find.text('Kept by the reader')).dy,
      greaterThan(tester.getTopLeft(find.text('Family name')).dy),
    );
  });

  testWidgets('shows an image value as a picture, full screen on a tap', (
    tester,
  ) async {
    await tester.pumpApp(
      const ClaimRows(
        claims: [ClaimEntry(label: 'Portrait', value: _png)],
      ),
    );

    expect(find.textContaining('data:image'), findsNothing);
    await tester.tap(find.byKey(const Key('claim_image')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(PhotoViewer), findsOneWidget);
  });

  testWidgets('an unreadable image value leaves its row empty', (tester) async {
    await tester.pumpApp(
      const ClaimRows(
        claims: [
          ClaimEntry(label: 'Portrait', value: 'data:image/png;base64,@@'),
        ],
      ),
    );
    expect(find.text('Portrait'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
