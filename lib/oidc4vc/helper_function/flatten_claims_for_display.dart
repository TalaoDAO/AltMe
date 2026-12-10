import 'dart:convert';

import 'package:altme/app/shared/helper_functions/get_display.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/oidc4vc/widget/claim_list.dart';
import 'package:selective_disclosure_jwt/selective_disclosure_jwt.dart';

/// The registered and SD-JWT housekeeping claims, which are not data about
/// the holder.
const _excludedSdJwtClaimKeys = {
  '_sd',
  '_sd_alg',
  'cnf',
  'iss',
  'sub',
  'iat',
  'nbf',
  'exp',
  'jti',
  'vct',
  'vct#integrity',
  'status',
};

/// The claims of an SD-JWT credential with every disclosure applied, or
/// `null` when [credentialModel] is not one. The stored `data` holds only
/// what is not selectively disclosable: the values are in the disclosures.
Map<String, dynamic>? _disclosedClaims(CredentialModel credentialModel) {
  final jwt = credentialModel.jwt;
  if (jwt == null || !jwt.contains('~')) return null;
  try {
    return SdJwtHandlerV1().unverifiedDecode(sdJwtToken: jwt).claims;
  } catch (_) {
    return null;
  }
}

const _excludedTopLevelClaimKeys = {
  'id',
  'type',
  '@context',
  'proof',
  'issuer',
  'credentialSchema',
  'credentialStatus',
  'issuanceDate',
  'issuedAt',
  'expirationDate',
  'validFrom',
  'validUntil',
};

/// Flattens a (Verifiable Credential-shaped) claims map into the exact
/// name/value pairs to show on a confirmation screen.
///
/// Prefers the `credentialSubject` object when present, since that is where
/// the actual disclosed attributes live in a VC; otherwise falls back to the
/// top-level map, minus VC housekeeping fields.
List<ClaimEntry> flattenClaimsForDisplay(Map<String, dynamic> data) {
  final subject = data['credentialSubject'];
  if (subject is Map<String, dynamic>) {
    final subjectClaims = _flatten(subject, excludeTopLevel: {'id', 'type'});
    return subjectClaims;
  }
  final claims = _flatten(data, excludeTopLevel: _excludedTopLevelClaimKeys);
  return claims;
}

/// Flattens the claim name/value pairs of one or more credentials about to
/// be shared with a verifier. Claim labels are prefixed with the
/// credential's type when more than one credential is presented, to avoid
/// ambiguity.
List<ClaimEntry> flattenCredentialsForDisplay(
  List<CredentialModel> credentials,
) {
  final multiple = credentials.length > 1;
  final entries = <ClaimEntry>[];

  for (final credentialModel in credentials) {
    final type = credentialModel.credentialPreview.type;
    final prefix = multiple && type.isNotEmpty ? type.last : '';

    for (final claim in flattenClaimsForDisplay(credentialModel.data)) {
      entries.add(
        ClaimEntry(
          label: prefix.isEmpty ? claim.label : '$prefix: ${claim.label}',
          value: claim.value,
        ),
      );
    }
  }

  return entries;
}

/// Builds translated claim name/value pairs for a single OIDC4VCI-issued
/// credential, using its `credentialSupported` metadata (`credential_metadata
/// .claims` / `claims`, each entry with a `path` and localized `display`).
/// Falls back to raw-key flattening when no such metadata is available.
List<ClaimEntry> buildTranslatedClaims({
  required CredentialModel credentialModel,
  required String languageCode,
}) {
  final credentialSupported = credentialModel.credentialSupported;
  final claimsList =
      credentialSupported?['credential_metadata']?['claims'] ??
      credentialSupported?['claims'];
  final disclosed = _disclosedClaims(credentialModel);

  if (claimsList is! List || claimsList.isEmpty) {
    if (disclosed != null) {
      return _flatten(disclosed, excludeTopLevel: _excludedSdJwtClaimKeys);
    }
    final claims = flattenClaimsForDisplay(credentialModel.data);
    return claims;
  }

  final entries = <ClaimEntry>[];
  for (final claim in claimsList) {
    if (claim is! Map<String, dynamic>) continue;
    final path = claim['path'];
    if (path is! List) continue;

    // mso_mdoc data elements live under credentialSubject, keyed by name
    // space, while their claim paths start at the name space.
    final value =
        _valueAtPath(disclosed, path) ??
        _valueAtPath(credentialModel.data, path) ??
        _valueAtPath(credentialModel.data['credentialSubject'], path);
    if (value == null) continue;

    final display = getDisplay(claim, languageCode);
    final label = (display is Map && display['name'] != null)
        ? display['name'].toString()
        : path.map((s) => s == null ? '*' : s.toString()).join(' > ');

    entries.add(
      ClaimEntry(
        label: label,
        value: value is Map || value is List
            ? jsonEncode(value)
            : value.toString(),
      ),
    );
  }

  if (entries.isNotEmpty) return entries;
  return disclosed != null
      ? _flatten(disclosed, excludeTopLevel: _excludedSdJwtClaimKeys)
      : flattenClaimsForDisplay(credentialModel.data);
}

dynamic _valueAtPath(dynamic data, List<dynamic> path) {
  dynamic current = data;
  for (final segment in path) {
    if (current is Map) {
      current = current[segment];
    } else if (current is List && segment is int) {
      current = (segment >= 0 && segment < current.length)
          ? current[segment]
          : null;
    } else {
      return null;
    }
    if (current == null) return null;
  }
  return current;
}

List<ClaimEntry> _flatten(
  dynamic data, {
  String prefix = '',
  Set<String> excludeTopLevel = const {},
}) {
  final entries = <ClaimEntry>[];

  if (data is Map) {
    data.forEach((key, value) {
      final keyStr = key.toString();
      if (prefix.isEmpty && excludeTopLevel.contains(keyStr)) return;

      final label = prefix.isEmpty ? keyStr : '$prefix.$keyStr';
      if (value is Map || value is List) {
        entries.addAll(_flatten(value, prefix: label));
      } else if (value != null) {
        entries.add(ClaimEntry(label: label, value: value.toString()));
      }
    });
  } else if (data is List) {
    for (var i = 0; i < data.length; i++) {
      entries.addAll(_flatten(data[i], prefix: '$prefix[$i]'));
    }
  }

  return entries;
}
