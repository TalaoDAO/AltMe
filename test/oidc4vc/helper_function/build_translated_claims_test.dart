import 'dart:convert';
import 'dart:io';

import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/oidc4vc/helper_function/flatten_claims_for_display.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('buildTranslatedClaims', () {
    final sdJwt = CredentialModel.fromJson(
      jsonDecode(
            File(
              'test/dashboard/home/tab_bar/credentials/present/pick/'
              'dcql_query/fixtures/qes_attestation.json',
            ).readAsStringSync(),
          )
          as Map<String, dynamic>,
    );

    test('takes the values of an SD-JWT from its disclosures', () {
      final claims = buildTranslatedClaims(
        credentialModel: sdJwt,
        languageCode: 'en',
      );

      final byLabel = {for (final c in claims) c.label: c.value};
      expect(byLabel['QTSP user identifier'], 'C_1235');
      expect(byLabel['Signing credential identifier'], 'DF6757874');
    });

    test('without claim metadata, lists the disclosed claims of an SD-JWT '
        'but not its housekeeping claims', () {
      final claims = buildTranslatedClaims(
        credentialModel: sdJwt.copyWith(credentialSupported: const {}),
        languageCode: 'en',
      );

      final labels = claims.map((c) => c.label);
      expect(labels, containsAll(['userName', 'credentialID']));
      expect(
        labels,
        isNot(anyOf(contains('cnf'), contains('_sd'), contains('vct'))),
      );
    });
  });
}
