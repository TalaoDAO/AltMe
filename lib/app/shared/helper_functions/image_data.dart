import 'dart:convert';
import 'dart:typed_data';

import 'package:jpeg2000/jpeg2000.dart';

/// The MIME type the app gives a JPEG 2000 picture, in a `data:` URI and as
/// a `value_type`.
const jpeg2000MimeType = 'image/jp2';

/// Whether [bytes] are a JPEG 2000 picture: a JP2 file or a bare codestream.
bool isJpeg2000(Uint8List bytes) =>
    _startsWith(bytes, _jp2Signature) || _startsWith(bytes, _j2kSignature);

/// The bytes of a picture given as a `data:` URI or as base64, ready for
/// `Image.memory`: a JPEG 2000 picture, which Flutter cannot decode, comes
/// back as a bitmap. `null` when [value] is not base64 or the picture cannot
/// be decoded.
Uint8List? decodeImageData(String value) {
  final cached = _cache.remove(value);
  if (cached != null) return _cache[value] = cached;

  final Uint8List bytes;
  try {
    bytes = base64Decode(value.split(',').last);
  } on FormatException {
    return null;
  }
  if (!isJpeg2000(bytes)) return bytes;

  // Decoding JPEG 2000 in Dart is slow: keep the last few pictures.
  final bitmap = jpeg2000ToBmp(bytes);
  if (bitmap == null) return null;
  if (_cache.length >= _cacheSize) _cache.remove(_cache.keys.first);
  return _cache[value] = bitmap;
}

/// [bytes], a JPEG 2000 picture, as a 24-bit BMP, a format Flutter decodes
/// on every platform. Transparent pixels are laid on white. `null` when the
/// picture cannot be decoded.
Uint8List? jpeg2000ToBmp(Uint8List bytes) {
  final JpxImage image;
  try {
    image = JpxImage()..parse(bytes);
  } on Object {
    return null;
  }
  final tiles = image.tiles;
  if (tiles.isEmpty) return null;

  // Tiles sit on the codestream's reference grid, which may not start at 0.
  final left = tiles.map((tile) => tile.left).reduce((a, b) => a < b ? a : b);
  final top = tiles.map((tile) => tile.top).reduce((a, b) => a < b ? a : b);
  final width = tiles
      .map((tile) => tile.left - left + tile.width)
      .reduce((a, b) => a > b ? a : b);
  final height = tiles
      .map((tile) => tile.top - top + tile.height)
      .reduce((a, b) => a > b ? a : b);
  if (width <= 0 || height <= 0) return null;

  const headerSize = 54;
  final rowSize = (width * 3 + 3) & ~3;
  final pixelsSize = rowSize * height;
  final bmp = Uint8List(headerSize + pixelsSize);
  ByteData.sublistView(bmp)
    // BITMAPFILEHEADER
    ..setUint8(0, 0x42) // B
    ..setUint8(1, 0x4d) // M
    ..setUint32(2, bmp.length, Endian.little)
    ..setUint32(10, headerSize, Endian.little)
    // BITMAPINFOHEADER; a negative height puts the first row at the top.
    ..setUint32(14, 40, Endian.little)
    ..setInt32(18, width, Endian.little)
    ..setInt32(22, -height, Endian.little)
    ..setUint16(26, 1, Endian.little)
    ..setUint16(28, 24, Endian.little)
    ..setUint32(34, pixelsSize, Endian.little);

  for (final tile in tiles) {
    final rgba = tile.items;
    for (var y = 0; y < tile.height; y++) {
      final row = headerSize + (tile.top - top + y) * rowSize;
      for (var x = 0; x < tile.width; x++) {
        final source = (y * tile.width + x) * 4;
        if (source + 3 >= rgba.length) break;
        final alpha = rgba[source + 3];
        final target = row + (tile.left - left + x) * 3;
        // BMP keeps blue, green, red.
        bmp[target] = _onWhite(rgba[source + 2], alpha);
        bmp[target + 1] = _onWhite(rgba[source + 1], alpha);
        bmp[target + 2] = _onWhite(rgba[source], alpha);
      }
    }
  }
  return bmp;
}

int _onWhite(int channel, int alpha) =>
    alpha == 255 ? channel : (channel * alpha + 255 * (255 - alpha)) ~/ 255;

bool _startsWith(Uint8List bytes, List<int> prefix) {
  if (bytes.length < prefix.length) return false;
  for (var i = 0; i < prefix.length; i++) {
    if (bytes[i] != prefix[i]) return false;
  }
  return true;
}

/// The JP2 signature box.
const _jp2Signature = [
  0x00, 0x00, 0x00, 0x0c, 0x6a, 0x50, 0x20, 0x20, 0x0d, 0x0a, 0x87, 0x0a, //
];

/// The SOC then SIZ markers that open a bare JPEG 2000 codestream.
const _j2kSignature = [0xff, 0x4f, 0xff, 0x51];

const _cacheSize = 8;

/// The decoded JPEG 2000 pictures, the most recently used last.
final _cache = <String, Uint8List>{};
