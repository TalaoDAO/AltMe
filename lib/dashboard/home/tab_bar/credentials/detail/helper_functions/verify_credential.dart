import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

int getPositionOfGZipBit(int index) => 7 - (index % 8);

int getByte(int index) => index ~/ 8;

/// The status at [index] in an IETF Token Status List: the `status_list` of
/// a status list token, referenced by a credential's `status.status_list`
/// (draft-ietf-oauth-status-list §4). [lst] is the base64url ZLIB-compressed
/// byte array and [bits] the number of bits per status: 1, 2, 4 or 8.
///
/// Statuses are packed from the least significant bit of each byte: index 0
/// is the lowest [bits] of the first byte. 0 is VALID.
int tokenStatusListStatus({
  required int index,
  required String lst,
  int bits = 1,
}) {
  if (!const [1, 2, 4, 8].contains(bits)) {
    throw FormatException('status list bits must be 1, 2, 4 or 8: $bits');
  }
  final bytes = decodeAndZlibDecompress(lst);
  final bitIndex = index * bits;
  return (bytes[bitIndex ~/ 8] >> (bitIndex % 8)) & ((1 << bits) - 1);
}

/// The bit at [index] in a W3C Bitstring Status List or StatusList2021: the
/// `encodedList` of a status list credential, referenced by a credential's
/// `credentialStatus`. [encodedList] is the base64url GZIP-compressed
/// bitstring.
///
/// Index 0 is the most significant bit of the first byte. 0 is not set.
int bitstringStatusListBit({required int index, required String encodedList}) {
  final bytes = decodeAndGzibDecompress(encodedList);
  return (bytes[getByte(index)] >> getPositionOfGZipBit(index)) & 1;
}

List<int> decodeAndZlibDecompress(String lst) {
  final compressedBytes = decodeEncodedList(lst);

  final zlib = ZLibCodec();
  final decompressedBytes = zlib.decode(compressedBytes);

  return decompressedBytes;
}

Uint8List decodeEncodedList(String lst) {
  var output = lst;
  while (output.length % 4 != 0) {
    // ignore: use_string_buffers
    output += '=';
  }
  final decoded = base64Url.decode(output);
  return decoded;
}

List<int> decodeAndGzibDecompress(String lst) {
  final compressedBytes = decodeEncodedList(lst);

  final gzib = GZipCodec();
  final decompressedBytes = gzib.decode(compressedBytes);

  return decompressedBytes;
}
