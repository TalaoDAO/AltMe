import 'package:altme/app/shared/message_handler/response_message.dart';
import 'package:altme/dashboard/home/tab_bar/credentials/models/credential_model/credential_model.dart';
import 'package:altme/dashboard/home/tab_bar/credentials/present/pick/dcql_query/dcql_mdoc_helper.dart';
import 'package:altme/selective_disclosure/selective_disclosure.dart';
import 'package:dcql/dcql.dart';
import 'package:oidc4vc/oidc4vc.dart';
import 'package:selective_disclosure_jwt/selective_disclosure_jwt.dart';
import 'package:vc_data_model/vc_data_model.dart'
    show didKeyVerificationMethod, jwkSigner, jwkSigningAlgorithm, signVpJwt;

// Whether the credential query [queryId] of [query] accepts several
// credentials (`multiple: true`, OpenID4VP 1.0 §6.1).
bool acceptsMultiple(DcqlCredentialQuery query, String queryId) =>
    query.credentials.any((c) => c.id == queryId && c.multiple);

// The indexes, in the matches of the credential query [queryId], of the
// credentials to present: those in [selection] for it, else every match
// of a query with `multiple: true` and the first match of any other.
Set<int> selectedMatchIndexes(
  DcqlQueryResult result,
  Map<String, Set<int>> selection,
  String queryId,
) {
  if (selection[queryId] case final picked?) return picked;
  final count = result.verifiableCredentials[queryId]?.length ?? 0;
  if (acceptsMultiple(result.query, queryId)) {
    return {for (var i = 0; i < count; i++) i};
  }
  return {if (count > 0) 0};
}

// [selection] after the user taps the match at [index] of the credential
// query [queryId]. A query with `multiple: true` toggles it, but keeps at
// least one match; any other query presents that match alone.
Map<String, Set<int>> toggleMatch(
  DcqlQueryResult result,
  Map<String, Set<int>> selection,
  String queryId,
  int index,
) {
  if (!acceptsMultiple(result.query, queryId)) {
    return {
      ...selection,
      queryId: {index},
    };
  }
  final current = selectedMatchIndexes(result, selection, queryId);
  if (!current.contains(index)) {
    return {
      ...selection,
      queryId: {...current, index},
    };
  }
  if (current.length < 2) return selection;
  return {
    ...selection,
    queryId: {...current}..remove(index),
  };
}

// A single DCQL credential query can match several wallet credentials of
// the same type (e.g. the user holds more than one instance of the
// requested vct). The matches the user selected are presented (see
// [selectedMatchIndexes]): one for a query without `multiple: true`, as
// many as they picked for one with it. Trim every match list down to them
// before the vp_token builder.
DcqlQueryResult selectMatchPerCredential(
  DcqlQueryResult result,
  Map<String, Set<int>> selection,
) {
  final trimmedVerifiableCredentials = <String, Iterable<DigitalCredential>>{};
  for (final MapEntry(key: queryId, value: matches)
      in result.verifiableCredentials.entries) {
    final picked = selectedMatchIndexes(result, selection, queryId);
    final kept = [
      for (final (index, matched) in matches.indexed)
        if (picked.contains(index)) matched,
    ];
    // A query without `multiple: true` presents exactly one credential.
    trimmedVerifiableCredentials[queryId] =
        acceptsMultiple(result.query, queryId) ? kept : kept.take(1);
  }

  final trimmedResult = DcqlQueryResult(
    query: result.query,
    verifiableCredentials: trimmedVerifiableCredentials,
    satisfiedClaimsByCredential: result.satisfiedClaimsByCredential,
    unsatisfiedClaimsByCredential: result.unsatisfiedClaimsByCredential,
    unsatisfiedQueryCredentialSets: result.unsatisfiedQueryCredentialSets,
    satisfiedMeta: result.satisfiedMeta,
    unsatisfiedMeta: result.unsatisfiedMeta,
    matchedCredentialSets: result.matchedCredentialSets,
  );
  return trimmedResult;
}

// Map the DCQL-matched DigitalCredential objects back to your original
// candidate (which still has the raw jwt string), using identity equality
// — same trick you already use.
DigitalCredential? findOriginal(
  DigitalCredential matched,
  List<DigitalCredential> packageFormatCredentials,
) => packageFormatCredentials.firstWhere((e) => identical(e, matched));

// The wallet-side credentials [result] presents, one per matched
// DigitalCredential, in the order of [candidates].
List<CredentialModel> presentedCandidates(
  DcqlQueryResult result,
  List<DigitalCredential> packageFormatCredentials,
  List<CredentialModel> candidates,
) => [
  for (final matches in result.verifiableCredentials.values)
    for (final matched in matches)
      candidates[packageFormatCredentials.indexWhere(
        (e) => identical(e, matched),
      )],
];

// Resolve a DCQL path (which may contain `null` wildcards) against the
// actual claims tree, returning the *concrete* path that was matched.
List<dynamic>? resolveConcretePath(
  dynamic current,
  List<dynamic> remaining,
  List<dynamic> acc,
) {
  if (remaining.isEmpty) return acc;
  if (current == null) return null;
  final head = remaining.first;
  final rest = remaining.sublist(1);

  if (current is Map<String, dynamic>) {
    if (!current.containsKey(head)) return null;
    final mapResult = resolveConcretePath(current[head], rest, [...acc, head]);
    return mapResult;
  }
  if (current is List) {
    if (head == null) {
      for (var i = 0; i < current.length; i++) {
        final resolved = resolveConcretePath(current[i], rest, [...acc, i]);
        if (resolved != null) return resolved;
      }
      return null;
    } else if (head is int && head >= 0 && head < current.length) {
      final indexResult = resolveConcretePath(current[head], rest, [
        ...acc,
        head,
      ]);
      return indexResult;
    }
  }
  return null;
}

DisclosurePath buildDisclosurePath(List<dynamic> concretePath) {
  var p = DisclosurePath.root();
  for (final seg in concretePath) {
    p = p.segment(seg.toString());
  }
  return p;
}

Future<String> buildPresentation({
  required CredentialModel credential,
  required List<List<dynamic>> requestedPaths, // from DcqlClaim.path
  required Uri uri,
  required Map<String, dynamic> privateKey,
  required ProofHeaderType proofHeaderType,
  JwtSigner? Function(String keyId)? credentialKeySigner,
  Map<String, dynamic> transactionClaims = const {},
}) async {
  final sdJwt = SelectiveDisclosure(credential);

  final encryptedValues = credential.jwt
      ?.split('~')
      .where((element) => element.isNotEmpty)
      .toList();

  String newJwt = '${encryptedValues![0]}~';
  for (final path in requestedPaths) {
    final disclosure = sdJwt.getSdFromKey(path[0] as String);
    if (disclosure != null) newJwt = '$newJwt$disclosure~';
  }

  // A Key Binding JWT is REQUIRED by the SD-JWT VC presentation format
  // whenever the credential carries a holder-binding key (`cnf`).
  if (credential.data['cnf'] != null) {
    final iat = (DateTime.now().millisecondsSinceEpoch / 1000).round();
    final sdHash = sh256Hash(newJwt);

    final kbPayload = {
      'nonce': uri.queryParameters['nonce'] ?? '',
      'aud': uri.queryParameters['client_id'] ?? '',
      'iat': iat,
      'sd_hash': sdHash,
      ...transactionClaims,
    };

    // A credential issued with a Wallet Key Attestation is bound to a key
    // this wallet's usual private key never signs with (Wallet Provider
    // Protocol §12) - its key store signs the Key Binding JWT directly,
    // instead of handing out a raw key to sign locally.
    final keyId = credential.keyId;
    final signer = keyId != null ? credentialKeySigner?.call(keyId) : null;

    final kbJwt = await signKeyBindingJwt(
      payload: kbPayload,
      mediaType: MediaType.selectiveDisclosure,
      signer: signer,
      tokenParameters: signer == null
          ? TokenParameters(
              privateKey: privateKey,
              did: '', // not used for the embedded-jwk KB-JWT header
              mediaType: MediaType.selectiveDisclosure,
              clientType: ClientType.p256JWKThumprint,
              proofHeaderType: proofHeaderType,
              clientId: '', // not used for the embedded-jwk KB-JWT header
            )
          : null,
    );

    newJwt = '$newJwt$kbJwt';
  }

  return newJwt;
}

/// The `vp+jwt` that presents the `vc+jwt` [credential] (VCDM 2.0 secured
/// with JOSE, ETSI TS 119 472-2 Annex A): one enveloped credential, with the
/// request's `nonce` and `client_id` (the `aud`) from [uri].
///
/// The EAA subject signs it (EAAP-JSON-LD W3C VC JOSE-02): the key of a
/// credential issued with a Wallet Key Attestation through
/// [credentialKeySigner], as for the Key Binding JWT, else [privateKey],
/// which the wallet sent in the issuance proof. A credential bound to a DID
/// (`credentialSubject.id`, without `cnf`) names the holder's DID URL in
/// `kid`.
Future<String> buildVpJwtPresentation({
  required CredentialModel credential,
  required Uri uri,
  required Map<String, dynamic> privateKey,
  JwtSigner? Function(String keyId)? credentialKeySigner,
}) {
  final vcJwt = credential.jwt;
  if (vcJwt == null) {
    throw StateError('a vc+jwt credential keeps its compact JWS in jwt');
  }
  final keyId = credential.keyId;
  final keySigner = keyId != null ? credentialKeySigner?.call(keyId) : null;

  String? kid;
  final subject = credential.data['credentialSubject'];
  final subjectId = switch (subject) {
    final Map<String, dynamic> map => map['id'],
    final List<dynamic> list when list.isNotEmpty && list.first is Map =>
      (list.first as Map)['id'],
    _ => null,
  };
  if (credential.data['cnf'] == null &&
      subjectId is String &&
      subjectId.startsWith('did:')) {
    if (subjectId.contains('#')) {
      kid = subjectId;
    } else if (subjectId.startsWith('did:key:')) {
      kid = didKeyVerificationMethod(subjectId);
    } else if (subjectId.startsWith('did:jwk:')) {
      kid = '$subjectId#0';
    } else {
      kid = subjectId;
    }
  }

  return signVpJwt(
    vcJwt: vcJwt,
    // A Wallet Key Attestation key is a P-256 key.
    alg: keySigner != null ? 'ES256' : jwkSigningAlgorithm(privateKey),
    nonce: uri.queryParameters['nonce'] ?? '',
    audience: uri.queryParameters['client_id'] ?? '',
    signer: keySigner ?? jwkSigner(privateKey),
    kid: kid,
  );
}

// --- Build the vp_token itself ---
//
// SD-JWT credentials present as SD-JWT + KB-JWT; mso_mdoc credentials as a
// DeviceResponse signed over [mdocSessionTranscript], which is required
// as soon as one is presented; vc+jwt credentials as one vp+jwt each. The
// KB-JWT of a credential that [transactionData] binds to carries the claims
// [transactionDataTypes] gives.
Future<Map<String, List<String>>> buildVpToken(
  DcqlQueryResult result,
  List<DigitalCredential> packageFormatCredentials,
  List<CredentialModel> candidates, // your wallet-side objects, same order
  Uri uri,
  Map<String, dynamic> privateKey,
  ProofHeaderType proofHeaderType, {
  required TransactionDataTypes transactionDataTypes,
  JwtSigner? Function(String keyId)? credentialKeySigner,
  List<Object?>? mdocSessionTranscript,
  List<TransactionDataItem> transactionData = const [],
}) async {
  final vpToken = <String, List<String>>{};

  for (final entry in result.verifiableCredentials.entries) {
    final queryId = entry.key;
    final matchedList = entry.value;

    // A query without claims asks for the whole credential.
    final requestedPaths =
        result.query.credentials
            .firstWhere((c) => c.id == queryId)
            .claims
            ?.map((c) => c.path)
            .toList() ??
        const <List<dynamic>>[];

    final presentations = <String>[];
    for (final matched in matchedList) {
      final original = findOriginal(matched, packageFormatCredentials);
      if (original == null) continue;
      final index = packageFormatCredentials.indexOf(original);
      final credential = candidates[index];

      final List<TransactionDataItem> boundTransactionData;
      try {
        boundTransactionData = transactionDataTypes.boundTo(
          transactionData,
          queryId,
          format: credential.format ?? '',
          // An mdoc is always bound to its device key.
          holderBound:
              original is MdocDigitalCredential ||
              credential.data['cnf'] != null,
        );
      } on TransactionDataException catch (e) {
        throw ResponseMessage(data: e.toJson());
      }

      if (original is W3cJoseDigitalCredential) {
        // A vp+jwt has no place for transaction data claims.
        if (boundTransactionData.isNotEmpty) {
          throw ResponseMessage(
            data: {
              'error': 'invalid_transaction_data',
              'error_description':
                  'transaction_data cannot be bound to a vp+jwt '
                  'presentation ($queryId)',
            },
          );
        }
        presentations.add(
          await buildVpJwtPresentation(
            credential: credential,
            uri: uri,
            privateKey: privateKey,
            credentialKeySigner: credentialKeySigner,
          ),
        );
        continue;
      }

      if (original is MdocDigitalCredential) {
        if (mdocSessionTranscript == null) {
          throw StateError('an mdoc presentation needs a SessionTranscript');
        }
        presentations.add(
          await buildMdocPresentation(
            credential: credential,
            requestedPaths: requestedPaths,
            sessionTranscript: mdocSessionTranscript,
          ),
        );
        continue;
      }

      presentations.add(
        await buildPresentation(
          credential: credential,
          requestedPaths: requestedPaths,
          uri: uri,
          privateKey: privateKey,
          proofHeaderType: proofHeaderType,
          credentialKeySigner: credentialKeySigner,
          transactionClaims: transactionDataTypes.keyBindingClaims(
            boundTransactionData,
          ),
        ),
      );
    }

    vpToken[queryId] = presentations;
  }

  return vpToken;
}
