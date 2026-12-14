import 'dart:convert';
import 'dart:typed_data';

import 'package:altme/app/shared/helper_functions/x509_subject_fields.dart';
import 'package:asn1lib/asn1lib.dart' as asn1lib;
import 'package:mdoc/mdoc.dart';
import 'package:mdoc_proximity/mdoc_proximity.dart';
import 'package:oidc4vc/oidc4vc.dart';
import 'package:trusted_list/trusted_list.dart';
import 'package:x509_plus/x509.dart' as x509;

/// Fetches the OpenID4VCI metadata of the credential issuer at [issuerUrl].
typedef IssuerMetadataFetcher =
    Future<OpenIdConfiguration> Function(String issuerUrl);

/// The trusted-list entry that vouches for the issuer of [document], or
/// `null`.
///
/// The rules of OIDC4VCI issuance: an issuer entry, registered for the
/// document type, one of whose root certificates signed the document signer's
/// certificate. Only the signer's certificate is offered to the roots: its
/// key is the one the MSO signature was checked with, and a root appended to
/// the `x5chain` must not vouch for a signer it did not sign.
///
/// Unlike the ISO/IEC 18013-5 certificate profile the reader also checks, this
/// does not judge the certificate extensions (CRL distribution point, EKU,
/// issuer alternative name), on which test issuers often fail.
TrustedEntity? readerTrustedIssuer({
  required TrustedList? trustedList,
  required ReaderDocument document,
}) {
  final signer = document.issuerCertificateChain.firstOrNull;
  if (trustedList == null || signer == null) return null;
  return trustedList.firstMatching(
    const TrustedEntityCriterion.ofType(TrustedEntityType.issuer) &
        TrustedEntityCriterion.signedByRootIn([base64.encode(signer)]) &
        TrustedEntityCriterion.offersAllVcTypes([document.docType]),
  );
}

/// Why the issuer of [document] is or is not trusted, line by line, for the
/// log (#3607).
///
/// The trust mark rests on two certificates, the document signer (DS)
/// certificate of the `x5chain` and the IACA root that issued it, checked two
/// ways; either is enough:
/// 1. the ISO/IEC 18013-5 Annex B profile, in the reader session, against the
///    roots of `readerTrustedRoots` (its errors are in [ReaderDocument]);
/// 2. the trusted list as in OIDC4VCI issuance ([readerTrustedIssuer]): an
///    issuer entry listing the document type, one of whose roots signed the
///    DS certificate.
///
/// For each root of each issuer entry, the report says which of the Annex B
/// conditions for "this root issued the DS certificate" hold (name, key
/// identifier, ECDSA signature, validity) and whether the trusted-list
/// signature check passes, so a failing anchor can be told apart from a
/// missing one.
List<String> readerIssuerTrustReport({
  required TrustedList? trustedList,
  required ReaderDocument document,
  DateTime? now,
}) {
  final at = now ?? DateTime.now();
  final der = document.issuerCertificateChain.firstOrNull;
  if (der == null) return ['${document.docType}: no x5chain, nothing to check'];
  final X509Certificate signer;
  try {
    signer = X509Certificate.fromDer(der);
  } on FormatException catch (e) {
    return ['${document.docType}: DS certificate unreadable: ${e.message}'];
  }
  final authorityKeyId = _keyIdentifier(
    () => signer.extension(_authorityKeyIdentifierOid)?.authorityKeyIdentifier,
  );
  final trustedIssuer = readerTrustedIssuer(
    trustedList: trustedList,
    document: document,
  );
  final chainLength = document.issuerCertificateChain.length;
  final signerLine =
      '${document.docType}: DS certificate "${signer.commonName}", issued by '
      '"${_issuerCommonName(der)}" (authority key id $authorityKeyId), '
      'valid ${_day(signer.notBefore)} to ${_day(signer.notAfter)}, '
      '$chainLength certificate(s) in the x5chain';
  final profileLine = document.isIssuerTrusted
      ? '1. ISO/IEC 18013-5 profile: passed'
      : '1. ISO/IEC 18013-5 profile: failed: '
            '${document.issuerTrustErrors.join('; ')}';
  final lines = [signerLine, profileLine];
  if (trustedList == null) {
    lines.add('2. trusted list: the wallet holds none');
  } else {
    lines.add(
      '2. trusted list "${trustedList.ecosystem}" (updated '
      '${trustedList.lastUpdated}, downloaded ${trustedList.uploadDateTime}): '
      '${trustedIssuer == null ? 'no match' : 'matched "${trustedIssuer.id}"'}',
    );
    final signerBase64 = base64.encode(der);
    for (final entity in trustedList.entities) {
      if (entity.type != TrustedEntityType.issuer) continue;
      final listsDocType = (entity.vcTypes ?? const <String>[]).contains(
        document.docType,
      );
      lines.add(
        '   issuer "${entity.id}": lists ${document.docType}: '
        '${_yesNo(listsDocType)}',
      );
      for (final root in entity.rootCertificates ?? const <String>[]) {
        final report = _rootReport(
          root,
          signer,
          signerBase64,
          authorityKeyId,
          at,
        );
        lines.add('     root $report');
      }
    }
  }
  lines.add(
    'trust mark: ${document.isIssuerTrusted
        ? 'trusted (ISO/IEC 18013-5 profile)'
        : trustedIssuer != null
        ? 'trusted (trusted list "${trustedIssuer.id}")'
        : 'not trusted'}',
  );
  return lines;
}

const _authorityKeyIdentifierOid = '2.5.29.35';
const _subjectKeyIdentifierOid = '2.5.29.14';

String _rootReport(
  String rootBase64,
  X509Certificate signer,
  String signerBase64,
  String authorityKeyId,
  DateTime at,
) {
  final X509Certificate root;
  try {
    root = X509Certificate.fromDer(base64.decode(rootBase64.trim()));
  } on FormatException catch (e) {
    return 'unreadable: ${e.message}';
  }
  final keyId = _keyIdentifier(
    () => root.extension(_subjectKeyIdentifierOid)?.subjectKeyIdentifier,
  );
  final checks = {
    'name is the DS issuer': _sameBytes(root.subject, signer.issuer),
    'key id ($keyId) is the DS authority key id':
        keyId != 'none' && keyId == authorityKeyId,
    'ECDSA signature of the DS': signer.isSignedBy(root),
    'valid now': root.isValidAt(at),
  };
  final signedForList = isCertificateSignedByRoot(
    certificateBase64: signerBase64,
    rootCertificateBase64: rootBase64.trim(),
  );
  final annexB = [
    for (final MapEntry(:key, :value) in checks.entries)
      '$key: ${_yesNo(value)}',
  ].join(', ');
  return '"${root.commonName}" (${root.signatureAlgorithm}): '
      'Annex B: $annexB; '
      'trusted-list signature check: ${_yesNo(signedForList)}';
}

String _keyIdentifier(Uint8List? Function() read) {
  try {
    final id = read();
    if (id == null) return 'none';
    return id.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
  } on FormatException {
    return 'malformed';
  }
}

/// The commonName of the issuer of the certificate [der].
String _issuerCommonName(Uint8List der) {
  try {
    final issuer = x509.X509Certificate.fromAsn1(
      asn1lib.ASN1Sequence.fromBytes(der),
    ).tbsCertificate.issuer;
    return issuer?.names
            .map((attributes) => attributes[x509CommonName])
            .nonNulls
            .firstOrNull
            ?.toString() ??
        'no CN';
  } on Object {
    return 'unreadable';
  }
}

bool _sameBytes(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

String _yesNo(bool value) => value ? 'yes' : 'no';

String _day(DateTime date) => date.toIso8601String().substring(0, 10);

/// Where the metadata of the issuer of [document] may be served, most
/// specific first: the `https` URIs and the DNS names of the document signer
/// certificate's subject and issuer alternative names, then the
/// [trustedIssuer] entry's endpoint and identifier.
List<String> readerIssuerUrls({
  required ReaderDocument document,
  TrustedEntity? trustedIssuer,
}) {
  final urls = <String>{};
  final signer = document.issuerCertificateChain.firstOrNull;
  if (signer != null) {
    try {
      final certificate = X509Certificate.fromDer(signer);
      for (final oid in const ['2.5.29.17', '2.5.29.18']) {
        final names = certificate.extension(oid);
        if (names == null) continue;
        urls
          ..addAll(names.uniformResourceIdentifiers.where(_isHttps))
          ..addAll(names.dnsNames.map((name) => 'https://$name'));
      }
    } on FormatException {
      // No names to read: the trusted-list entry may still say.
    }
  }
  if (trustedIssuer != null) {
    urls.addAll(
      [trustedIssuer.endpoint, trustedIssuer.id].nonNulls.where(_isHttps),
    );
  }
  return [for (final url in urls) _withoutTrailingSlash(url)];
}

/// The identifier of the credential configuration of [metadata] that issues
/// mdocs of [docType], or `null`.
String? readerCredentialConfigurationId(
  OpenIdConfiguration metadata,
  String docType,
) {
  final configurations = metadata.credentialConfigurationsSupported;
  if (configurations is! Map<String, dynamic>) return null;
  for (final MapEntry(:key, :value) in configurations.entries) {
    if (value is Map<String, dynamic> && value['doctype'] == docType) {
      return key;
    }
  }
  return null;
}

bool _isHttps(String url) => Uri.tryParse(url)?.scheme == 'https';

/// `https://issuer.example/` → `https://issuer.example`: the metadata path
/// is appended to it.
String _withoutTrailingSlash(String url) =>
    url.endsWith('/') ? url.substring(0, url.length - 1) : url;
