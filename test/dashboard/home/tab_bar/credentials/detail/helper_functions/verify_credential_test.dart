import 'dart:convert';
import 'dart:io';

import 'package:altme/dashboard/home/tab_bar/credentials/detail/helper_functions/verify_credential.dart';
import 'package:flutter_test/flutter_test.dart';

/// A base64url, unpadded, ZLIB-compressed IETF Token Status List `lst`.
String _zlibList(List<int> bytes) =>
    base64Url.encode(ZLibCodec().encode(bytes)).replaceAll('=', '');

/// A base64url GZIP-compressed W3C `encodedList`.
String _gzipList(List<int> bytes) =>
    base64Url.encode(GZipCodec().encode(bytes));

void main() {
  group('tokenStatusListStatus', () {
    test('reads index 0 from the least significant bit of the first byte', () {
      final lst = _zlibList([0x01, 0x00]);

      expect(tokenStatusListStatus(index: 0, lst: lst), 1);
      expect(tokenStatusListStatus(index: 7, lst: lst), 0);
    });

    test('reads index 7 from the most significant bit of the first byte', () {
      final lst = _zlibList([0x80, 0x00]);

      expect(tokenStatusListStatus(index: 7, lst: lst), 1);
      expect(tokenStatusListStatus(index: 0, lst: lst), 0);
    });

    test('reads the second byte from index 8', () {
      final lst = _zlibList([0x00, 0x02]);

      expect(tokenStatusListStatus(index: 9, lst: lst), 1);
      expect(tokenStatusListStatus(index: 14, lst: lst), 0);
    });

    test('reads a status of several bits', () {
      // Two bits per status, from the least significant bits: index 0 is
      // 0b01 (INVALID), 1 is 0b00, 2 is 0b10 (SUSPENDED), 3 is 0b11.
      final lst = _zlibList([0xE1]);

      expect(tokenStatusListStatus(index: 0, lst: lst, bits: 2), 1);
      expect(tokenStatusListStatus(index: 1, lst: lst, bits: 2), 0);
      expect(tokenStatusListStatus(index: 2, lst: lst, bits: 2), 2);
      expect(tokenStatusListStatus(index: 3, lst: lst, bits: 2), 3);
    });

    test('rejects a number of bits the specification does not allow', () {
      expect(
        () => tokenStatusListStatus(index: 0, lst: _zlibList([0]), bits: 3),
        throwsFormatException,
      );
    });

    test('reads the revoked index of a status list token from the hub', () {
      // `status_list.lst` of openid4vc-hub.com/status-lists/670237be-…, whose
      // only revoked Referenced Token is 691497.
      const lst =
          'eNrt0AEJAAAAAqDo_-igHTrBBAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA'
          'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA'
          'AAAAuCoAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAGF'
          'zjAAM';

      expect(tokenStatusListStatus(index: 691497, lst: lst), 1);
      expect(tokenStatusListStatus(index: 691502, lst: lst), 0);
      expect(tokenStatusListStatus(index: 480492, lst: lst), 0);
    });
  });

  group('bitstringStatusListBit', () {
    test('reads index 0 from the most significant bit of the first byte', () {
      final encodedList = _gzipList([0x80, 0x00]);

      expect(bitstringStatusListBit(index: 0, encodedList: encodedList), 1);
      expect(bitstringStatusListBit(index: 7, encodedList: encodedList), 0);
    });

    test('reads index 7 from the least significant bit of the first byte', () {
      final encodedList = _gzipList([0x01, 0x00]);

      expect(bitstringStatusListBit(index: 7, encodedList: encodedList), 1);
      expect(bitstringStatusListBit(index: 0, encodedList: encodedList), 0);
    });

    test('reads an unset bit of a StatusList2021 encoded list', () {
      const encodedList = 'H4sIAAMY_WcC_2NgGFgAAJ36qMKAAAAA';

      expect(bitstringStatusListBit(index: 1, encodedList: encodedList), 0);
    });
  });
}
