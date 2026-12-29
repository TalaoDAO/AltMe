import 'dart:convert';

import 'package:altme/app/shared/helper_functions/get_display.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/oidc4vc/widget/claim_list.dart';
import 'package:oidc4vc/oidc4vc.dart';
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
  // The JOSE claims and wallet bookkeeping of a JWT-secured credential.
  'jwt',
  'iss',
  'sub',
  'iat',
  'nbf',
  'exp',
  'jti',
  'cnf',
};

/// Flattens a (Verifiable Credential-shaped) claims map into the exact
/// name/value pairs to show on a confirmation screen.
///
/// Prefers the `credentialSubject` object when present, since that is where
/// the actual disclosed attributes live in a VC; otherwise falls back to the
/// top-level map, minus VC housekeeping fields.
///
/// A VCDM 2.0 credential may have several subjects: each one's claims
/// follow its position, from 1, when there is more than one.
List<ClaimEntry> flattenClaimsForDisplay(Map<String, dynamic> data) {
  final subject = data['credentialSubject'];
  if (subject is Map<String, dynamic>) {
    final subjectClaims = _flatten(subject, excludeTopLevel: {'id', 'type'});
    return subjectClaims;
  }
  if (subject is List && subject.isNotEmpty) {
    final subjects = subject.whereType<Map<String, dynamic>>().toList();
    if (subjects.length == 1) {
      return _flatten(subjects.single, excludeTopLevel: {'id', 'type'});
    }
    return [
      for (final (index, entry) in subjects.indexed) ...[
        ClaimEntry(label: '${index + 1}', value: ''),
        for (final claim in _flatten(entry, excludeTopLevel: {'id', 'type'}))
          ClaimEntry(
            label: claim.label,
            value: claim.value,
            note: claim.note,
            depth: claim.depth + 1,
          ),
      ],
    ];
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

  final metadataClaims = <(List<dynamic>, Map<String, dynamic>)>[
    for (final claim in claimsList)
      if (claim is Map<String, dynamic> && claim['path'] is List)
        (claim['path'] as List<dynamic>, claim),
  ];

  /// The display name the metadata gives the claim at [path], if any.
  String? nameOf(List<dynamic> path) {
    for (final (claimPath, claim) in metadataClaims) {
      if (_samePath(claimPath, path)) {
        final display = getDisplay(claim, languageCode);
        if (display is Map && display['name'] != null) {
          return display['name'].toString();
        }
      }
    }
    return null;
  }

  String labelOf(List<dynamic> path) => nameOf(path) ?? _readableKey(path.last);

  bool hasListedChildren(List<dynamic> path) => metadataClaims.any(
    (claim) =>
        claim.$1.length > path.length &&
        _samePath(claim.$1.sublist(0, path.length), path),
  );

  // The paths of an mdoc start at the name space, which is not a parent.
  final first = credentialModel.format.toString() == VCFormatType.mdoc.vcValue
      ? 1
      : 0;

  // A nested claim follows its parent, one level in: a parent the
  // metadata does not list still gets its row, once.
  final entries = <ClaimEntry>[];
  final shown = <String>{};
  for (final (path, _) in metadataClaims) {
    if (!shown.add(jsonEncode(path))) continue;

    // mso_mdoc data elements live under credentialSubject, keyed by name
    // space, while their claim paths start at the name space.
    final value =
        _valueAtPath(disclosed, path) ??
        _valueAtPath(credentialModel.data, path) ??
        _valueAtPath(credentialModel.data['credentialSubject'], path);
    if (value == null) continue;

    for (var length = first + 1; length < path.length; length++) {
      final parent = path.sublist(0, length);
      if (shown.add(jsonEncode(parent))) {
        entries.add(
          ClaimEntry(
            label: labelOf(parent),
            value: '',
            depth: length - 1 - first,
          ),
        );
      }
    }

    final depth = path.length - 1 - first;
    if (value is Map && hasListedChildren(path)) {
      entries.add(ClaimEntry(label: labelOf(path), value: '', depth: depth));
    } else {
      entries.addAll(
        claimRows(
          label: labelOf(path),
          value: value,
          path: path,
          depth: depth,
          labelOf: labelOf,
        ),
      );
    }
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

/// The rows of the top-level claims of [data], but those in
/// [excludeTopLevel], each nested claim below its parent (see [claimRows]).
List<ClaimEntry> _flatten(
  Map<String, dynamic> data, {
  Set<String> excludeTopLevel = const {},
}) => [
  for (final MapEntry(:key, :value) in data.entries)
    if (!excludeTopLevel.contains(key))
      ...claimRows(
        label: key,
        value: value,
        path: [key],
        labelOf: (path) => path.last.toString(),
      ),
];

/// The rows of one claim, never its JSON: a plain value in one row; a list
/// of plain values joined in one row; an object, or a list of objects, as a
/// row with its [label] only, then its members one level in.
///
/// [path] is where the claim is, from the credential's root: a member at
/// `[...path, key]` is labelled by [labelOf] (by default its key made
/// readable, `place_of_birth` → `Place Of Birth`), an item of a list by its
/// position from 1. [format] says how a plain value reads (by default its
/// `toString`).
List<ClaimEntry> claimRows({
  required String label,
  required Object? value,
  List<dynamic> path = const [],
  int depth = 0,
  String Function(List<dynamic> path)? labelOf,
  String Function(Object value)? format,
}) {
  final labelAt = labelOf ?? (path) => _readableKey(path.last);
  final text = format ?? (value) => value.toString();
  List<ClaimEntry> rows(
    String label,
    Object? value,
    List<dynamic> path,
    int depth,
  ) {
    if (value == null) return const [];
    if (value is Map) {
      return [
        ClaimEntry(label: label, value: '', depth: depth),
        for (final MapEntry(:key, :value) in value.entries)
          ...rows(labelAt([...path, key]), value, [...path, key], depth + 1),
      ];
    }
    if (value is List) {
      if (value.every((item) => item is! Map && item is! List)) {
        return [
          ClaimEntry(
            label: label,
            value: value.whereType<Object>().map(text).join(', '),
            depth: depth,
          ),
        ];
      }
      return [
        ClaimEntry(label: label, value: '', depth: depth),
        for (var i = 0; i < value.length; i++)
          ...rows('${i + 1}', value[i], [...path, i], depth + 1),
      ];
    }
    return [ClaimEntry(label: label, value: text(value), depth: depth)];
  }

  return rows(label, value, path, depth);
}

/// `place_of_birth` → `Place Of Birth`: the label of a claim the issuer
/// gave no display name.
String _readableKey(dynamic key) => key == null
    ? '*'
    : key
          .toString()
          .split(RegExp('[_-]+'))
          .where((word) => word.isNotEmpty)
          .map((word) => '${word[0].toUpperCase()}${word.substring(1)}')
          .join(' ');

/// Whether the claim path [a] of the metadata names [b]: a `null` in [a],
/// every item of a list, names any position.
bool _samePath(List<dynamic> a, List<dynamic> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i] && !(a[i] == null && b[i] is int)) return false;
  }
  return true;
}
