import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:altme/app/shared/helper_functions/image_data.dart';
import 'package:altme/app/shared/helper_functions/value_type_if_null.dart';
import 'package:altme/oidc4vc/helper_function/mdoc_credential_data.dart';
import 'package:flutter_test/flutter_test.dart';

/// A 48 x 64 colour picture, lossless: as a JP2 file, as a bare codestream,
/// and as raw RGB, row by row, to compare with.
Uint8List _fixture(String name) =>
    File('test/app/shared/helper_functions/fixtures/$name').readAsBytesSync();

/// The size and RGBA pixels Flutter decodes from [bytes].
Future<(int, int, Uint8List)> _decodeWithFlutter(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final image = (await codec.getNextFrame()).image;
  final pixels = await image.toByteData();
  return (image.width, image.height, pixels!.buffer.asUint8List());
}

void main() {
  final jp2 = _fixture('portrait.jp2');
  final j2k = _fixture('portrait.j2k');
  final rgb = _fixture('portrait.rgb');

  group('isJpeg2000', () {
    test('recognises a JP2 file and a bare codestream', () {
      expect(isJpeg2000(jp2), isTrue);
      expect(isJpeg2000(j2k), isTrue);
    });

    test('rejects JPEG, PNG and short data', () {
      expect(isJpeg2000(Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0])), isFalse);
      expect(isJpeg2000(Uint8List.fromList([0x89, 0x50, 0x4e, 0x47])), isFalse);
      expect(isJpeg2000(Uint8List.fromList([0xff, 0x4f])), isFalse);
    });
  });

  group('jpeg2000ToBmp', () {
    for (final (name, bytes) in [('JP2 file', jp2), ('codestream', j2k)]) {
      test('turns a $name into a bitmap Flutter decodes', () async {
        final bmp = jpeg2000ToBmp(bytes)!;
        expect(bmp.sublist(0, 2), ascii.encode('BM'));

        final (width, height, rgba) = await _decodeWithFlutter(bmp);
        expect((width, height), (48, 64));
        for (var i = 0; i < width * height; i++) {
          expect(rgba.sublist(i * 4, i * 4 + 4), [
            ...rgb.sublist(i * 3, i * 3 + 3),
            255,
          ], reason: 'pixel $i');
        }
      });
    }

    test('gives null for broken data', () {
      expect(jpeg2000ToBmp(jp2.sublist(0, 40)), isNull);
    });
  });

  group('decodeImageData', () {
    test('decodes a JPEG 2000 data URI into a bitmap', () {
      final bytes = decodeImageData(
        'data:image/jp2;base64,${base64.encode(jp2)}',
      )!;
      expect(bytes.sublist(0, 2), ascii.encode('BM'));
    });

    test('decodes bare base64 JPEG 2000 too', () {
      final bytes = decodeImageData(base64.encode(j2k))!;
      expect(bytes.sublist(0, 2), ascii.encode('BM'));
    });

    test('keeps the bytes of other pictures as they are', () {
      expect(decodeImageData('data:image/jpeg;base64,/9j/4AEC'), [
        0xff,
        0xd8,
        0xff,
        0xe0,
        1,
        2,
      ]);
    });

    test('gives null for what is not base64', () {
      expect(decodeImageData('data:image/png;base64,%%%'), isNull);
    });

    test('gives null for a JPEG 2000 picture it cannot decode', () {
      final broken = base64.encode(jp2.sublist(0, 40));
      expect(decodeImageData('data:image/jp2;base64,$broken'), isNull);
    });
  });

  group('valueTypeIfNull', () {
    test('gives image/jp2 for every JPEG 2000 data URI', () {
      for (final type in ['jp2', 'jpx', 'j2k', 'jpeg2000']) {
        expect(
          valueTypeIfNull('data:image/$type;base64,AAAADGpQ'),
          jpeg2000MimeType,
        );
      }
    });

    test('still gives JPEG and PNG, and null for text', () {
      expect(valueTypeIfNull('data:image/jpeg;base64,/9j/'), 'image/jpeg');
      expect(valueTypeIfNull('data:image/png;base64,iVBO'), 'image/png');
      expect(valueTypeIfNull('Doe'), isNull);
    });
  });

  group('mdocImageDataUri', () {
    test('gives a JPEG 2000 mdoc element an image/jp2 data URI', () {
      expect(
        mdocImageDataUri(jp2),
        'data:image/jp2;base64,${base64.encode(jp2)}',
      );
      expect(
        mdocImageDataUri(j2k),
        'data:image/jp2;base64,${base64.encode(j2k)}',
      );
    });
  });
}
