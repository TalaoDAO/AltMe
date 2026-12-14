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

    group('nested claims', () {
      Map<String, dynamic> claim(List<dynamic> path, [String? name]) => {
        'path': path,
        // As decoded from JSON.
        if (name != null)
          'display': <dynamic>[
            <String, dynamic>{'name': name, 'locale': 'en'},
          ],
      };

      // As the PID of https://sandbox.openid4vc-hub.com/issuer/core/8.
      final pid = sdJwt.copyWith(
        data: {
          'family_name': 'Papadopoulos',
          'place_of_birth': {'locality': 'Amarousio Attikis'},
          'nationalities': ['GR'],
          'address': {'street_address': 'Main St 1', 'country': 'GR'},
        },
        credentialSupported: {
          'credential_metadata': {
            'claims': [
              claim(['family_name'], 'Family Name'),
              claim(['place_of_birth'], 'Place of Birth'),
              claim(['place_of_birth', 'locality']),
              claim(['nationalities'], 'Nationalities'),
              claim(['address', 'street_address'], 'Street'),
              claim(['address'], 'Address'),
            ],
          },
        },
      );

      List<(String, String, int)> rows(CredentialModel credential) => [
        for (final c in buildTranslatedClaims(
          credentialModel: credential,
          languageCode: 'en',
        ))
          (c.label, c.value, c.depth),
      ];

      test('show the parent in one row, its members one level in below, and '
          'a list of plain values joined', () {
        expect(rows(pid), [
          ('Family Name', 'Papadopoulos', 0),
          ('Place of Birth', '', 0),
          ('Locality', 'Amarousio Attikis', 1),
          ('Nationalities', 'GR', 0),
          // A parent listed after its member comes first, once.
          ('Address', '', 0),
          ('Street', 'Main St 1', 1),
        ]);
      });

      test('list every member of an object the metadata does not detail', () {
        final credential = pid.copyWith(
          credentialSupported: {
            'claims': [
              claim(['address'], 'Address'),
            ],
          },
        );

        expect(rows(credential), [
          ('Address', '', 0),
          ('Street Address', 'Main St 1', 1),
          ('Country', 'GR', 1),
        ]);
      });

      test('do not take the name space of an mdoc for a parent', () {
        final mdoc = pid.copyWith(
          format: 'mso_mdoc',
          data: {
            'credentialSubject': {
              'org.iso.18013.5.1': {'family_name': 'Doe'},
            },
          },
          credentialSupported: {
            'claims': [
              claim(['org.iso.18013.5.1', 'family_name'], 'Family Name'),
            ],
          },
        );

        expect(rows(mdoc), [('Family Name', 'Doe', 0)]);
      });
    });
  });
}
