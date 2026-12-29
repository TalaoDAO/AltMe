import 'dart:convert';

import 'package:vc_data_model/vc_data_model.dart';

/// The issuer key of the test `vc+jwt` credentials (P-256).
const vcJwtIssuerJwk = <String, dynamic>{
  'kty': 'EC',
  'crv': 'P-256',
  'x': 'AkuPFRn1hcAdIyd9RwFSNI7hNGUgzkKjLwfe7PE9lEc',
  'y': 'LEIHD0xgbTNB7k6eXU7xVjHsvx4-TmfWpj8F7d0Bu0w',
  'd': 'VKRtsc6OlgMHxw--eSdYXFox65vAYJ50-GSGnus_w4M',
};

/// The holder key bound in the `cnf` of the test credentials (P-256).
const vcJwtHolderJwk = <String, dynamic>{
  'kty': 'EC',
  'crv': 'P-256',
  'x': 'd7zVoQoN-Yxf97PJIPpynilV0M3G-3V79GOqPRZJirw',
  'y': 'mUTfUCL2Ia2LiH1LfsePh7Q6MoA_uXXKCgA4Qb7BQOE',
  'd': 'JkSpt-5IA0rMI0LBzOgwmxq-O8hs9UdzuMe1LPyt06k',
};

/// The public part of the EC key [jwk].
Map<String, dynamic> publicJwkOf(Map<String, dynamic> jwk) =>
    Map.of(jwk)..remove('d');

/// The `did:jwk` of [jwk]: an issuer the verifier resolves offline.
String didJwkOf(Map<String, dynamic> jwk) {
  final encoded = base64Url.encode(utf8.encode(jsonEncode(publicJwkOf(jwk))));
  return 'did:jwk:${encoded.replaceAll('=', '')}';
}

/// The issuer of the test credentials.
final vcJwtIssuer = didJwkOf(vcJwtIssuerJwk);

String _iso(DateTime time) =>
    '${time.toUtc().toIso8601String().split('.').first}Z';

/// A VCDM 2.0 credential issued by [vcJwtIssuer] to the holder of
/// [vcJwtHolderJwk], valid from yesterday for a year. [changes] replace its
/// properties; a null value removes one.
Map<String, dynamic> vcdm2Credential([
  Map<String, dynamic> changes = const {},
]) {
  final now = DateTime.now();
  return {
    '@context': ['https://www.w3.org/ns/credentials/v2'],
    'id': 'urn:uuid:5d0f1c4e-36a4-4f3c-9c27-6e1b0b6f2f11',
    'type': ['VerifiableCredential', 'ExampleEaaCredential'],
    'issuer': {
      'id': vcJwtIssuer,
      'issuing_authority': {'en': 'Example Authority', 'fr': 'Autorité'},
      'issuing_country': 'FR',
    },
    'validFrom': _iso(now.subtract(const Duration(days: 1))),
    'validUntil': _iso(now.add(const Duration(days: 365))),
    'credentialSubject': {
      'id': 'urn:uuid:holder',
      'family_name': 'Doe',
      'given_name': 'Jane',
    },
    'cnf': {'jwk': publicJwkOf(vcJwtHolderJwk)},
    ...changes,
  }..removeWhere((_, value) => value == null);
}

/// [credential] signed as a `vc+jwt` with [privateJwk]; [header] entries
/// are added to `alg` and `typ`.
Future<String> signTestVcJwt(
  Map<String, dynamic> credential, {
  Map<String, dynamic> privateJwk = vcJwtIssuerJwk,
  Map<String, dynamic> header = const {},
}) => jwkSigner(privateJwk)({
  'alg': jwkSigningAlgorithm(privateJwk),
  'typ': 'vc+jwt',
  ...header,
}, credential);
