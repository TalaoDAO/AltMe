import 'package:altme/app/shared/message_handler/response_message.dart';
import 'package:altme/dashboard/home/tab_bar/credentials/models/credential_model/credential_model.dart';
import 'package:oidc4vc/oidc4vc.dart';
import 'package:trusted_list/trusted_list.dart';
import 'package:vc_data_model/vc_data_model.dart';

/// The data stored for the VCDM 2.0 credential secured with JOSE [vcJwt] (a
/// `vc+jwt`, VC-JOSE-COSE §3.1.1): its payload, which is the credential,
/// plus what the wallet reads on every stored credential - `jwt`, the
/// compact JWS itself, and `expirationDate` / `issuanceDate`, from
/// `validUntil` / `validFrom`.
///
/// Throws a [ResponseMessage] when [vcJwt] is not a compact JWS whose
/// payload is a JSON object. Its signature is not checked here.
Map<String, dynamic> vcJwtCredentialData(String vcJwt) {
  final compact = vcJwt.trim();
  final CompactJws jws;
  try {
    jws = CompactJws.parse(compact);
  } on VcException catch (error) {
    throw ResponseMessage(
      data: {
        'error': 'invalid_format',
        'error_description':
            'The vc+jwt is not a compact JWS: ${error.message}',
      },
    );
  }
  final payload = jws.payload;
  final validUntil = payload['validUntil'];
  final validFrom = payload['validFrom'];
  return {
    ...payload,
    'jwt': compact,
    if (validUntil is String) 'expirationDate': validUntil,
    if (validFrom is String) 'issuanceDate': validFrom,
  };
}

/// The name of the issuer of a `vc+jwt` in [languageCode], from its
/// `issuer` object: `issuing_authority` (ETSI TS 119 472-1 clause 7.2.4),
/// else `name` (VCDM 2.0 §4.7). Either is a string, a map of language codes
/// to names, or VCDM 2.0 language value objects (`@value`, `@language`).
/// `null` when the issuer has no name.
String? vcJwtIssuerName(Object? issuer, String languageCode) {
  if (issuer is! Map) return null;
  return _localized(issuer['issuing_authority'], languageCode) ??
      _localized(issuer['name'], languageCode);
}

String? _localized(Object? value, String languageCode) {
  switch (value) {
    case final String name when name.isNotEmpty:
      return name;
    case final Map<dynamic, dynamic> map when map.containsKey('@value'):
      return _localized(map['@value'], languageCode);
    case final Map<dynamic, dynamic> map:
      final names = {
        for (final MapEntry(:key, :value) in map.entries)
          if (value is String && value.isNotEmpty) '$key': value,
      };
      return names[languageCode] ?? names['en'] ?? names.values.firstOrNull;
    case final List<dynamic> list:
      final names = {
        for (final entry in list.whereType<Map<dynamic, dynamic>>())
          if (entry['@value'] case final String name when name.isNotEmpty)
            '${entry['@language'] ?? ''}': name,
      };
      return names[languageCode] ?? names['en'] ?? names.values.firstOrNull;
  }
  return null;
}

/// The credential the card of the stored `vc+jwt` [data] shows: its first
/// `credentialSubject`, issued by the issuer named in [languageCode] (see
/// [vcJwtIssuerName]).
Map<String, dynamic> vcJwtPreviewData(
  Map<String, dynamic> data,
  String languageCode,
) {
  final subjects = data['credentialSubject'];
  final subject = switch (subjects) {
    final List<dynamic> list =>
      list.whereType<Map<String, dynamic>>().firstOrNull ?? const {},
    final Map<String, dynamic> map => map,
    _ => const <String, dynamic>{},
  };
  final issuerName = vcJwtIssuerName(data['issuer'], languageCode);
  return {
    ...data,
    'credentialSubject': {
      ...subject,
      if (issuerName != null && subject['issuedBy'] == null)
        'issuedBy': {'name': issuerName},
    },
  };
}

/// Whether [trustedList] trusts the issuer of [vcJwt] for [vcTypes], as it
/// trusts an SD-JWT VC issuer: an issuer entry registered for them whose
/// root certificate signed the `x5c` chain of the credential's header.
/// False when the header has no `x5c` (a DID, `x5u` or JWKS key).
bool isVcJwtIssuerTrusted({
  required String vcJwt,
  required TrustedList trustedList,
  required List<String> vcTypes,
}) {
  final List<String> x5c;
  try {
    x5c = switch (CompactJws.parse(vcJwt.trim()).header['x5c']) {
      final List<dynamic> chain when chain.isNotEmpty => [
        for (final certificate in chain) '$certificate',
      ],
      _ => const [],
    };
  } on VcException {
    return false;
  }
  if (x5c.isEmpty) return false;
  return trustedList.firstMatching(
        const TrustedEntityCriterion.ofType(TrustedEntityType.issuer) &
            TrustedEntityCriterion.signedByRootIn(x5c) &
            TrustedEntityCriterion.offersAllVcTypes(vcTypes),
      ) !=
      null;
}

/// Whether every one of [credentials] is a `vc+jwt` whose issuer
/// [trustedList] trusts for [vcTypes] (see [isVcJwtIssuerTrusted]). False
/// when there is none.
bool areVcJwtIssuersTrusted({
  required List<CredentialModel> credentials,
  required TrustedList trustedList,
  required List<String> vcTypes,
}) =>
    credentials.isNotEmpty &&
    credentials.every(
      (credential) =>
          credential.getFormat == VCFormatType.vcJwt.vcValue &&
          credential.jwt != null &&
          isVcJwtIssuerTrusted(
            vcJwt: credential.jwt!,
            trustedList: trustedList,
            vcTypes: vcTypes,
          ),
    );
