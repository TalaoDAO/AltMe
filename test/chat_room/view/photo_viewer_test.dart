import 'dart:convert';

import 'package:altme/chat_room/chat_room.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:photo_view/photo_view.dart';

// A 1x1 PNG.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('shows the picture on the page colour of the $brightness '
        'theme, its close button readable on it', (tester) async {
      final theme = ThemeData(brightness: brightness);
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: PhotoViewer(imageProvider: MemoryImage(_png)),
        ),
      );

      final photoView = tester.widget<PhotoView>(find.byType(PhotoView));
      expect(photoView.backgroundDecoration?.color, theme.colorScheme.surface);
      expect(
        tester.widget<CloseButton>(find.byType(CloseButton)).color,
        theme.colorScheme.onSurface,
      );
    });
  }
}
