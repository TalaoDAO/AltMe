import 'dart:convert';

import 'package:asn1lib/asn1lib.dart' as asn1lib;
import 'package:x509_plus/x509.dart' as x509;

/// Extracts the leaf certificate (x5c[0]) from a decoded JWT header, if any.
String? leafCertFromX5c(Map<String, dynamic> jwtHeader) {
  final x5c = jwtHeader['x5c'];
  if (x5c is List && x5c.isNotEmpty) {
    final leafCert = x5c.first.toString();
    return leafCert;
  }
  return null;
}

/// The commonName (CN) subject attribute, 2.5.4.3.
const x509CommonName = x509.ObjectIdentifier([2, 5, 4, 3]);

/// The organizationName (O) subject attribute, 2.5.4.10.
const x509OrganizationName = x509.ObjectIdentifier([2, 5, 4, 10]);

/// Reads the subject attribute [oid] (e.g. [x509CommonName],
/// [x509OrganizationName]) of a base64-encoded DER x509 certificate, as found
/// in the 'x5c' header of a signed JWT.
///
/// The attribute is looked up by OID, never by name: x509_plus's
/// `ObjectIdentifier.name` throws on the OIDs it has no name for, such as the
/// `organizationIdentifier` (2.5.4.97) of EUDI access certificates (#3609).
String? x509SubjectField(
  String certBase64, {
  required x509.ObjectIdentifier oid,
}) {
  try {
    final decoded = base64Decode(certBase64);
    final seq = asn1lib.ASN1Sequence.fromBytes(decoded);
    final cert = x509.X509Certificate.fromAsn1(seq);
    final subject = cert.tbsCertificate.subject;
    if (subject == null) return null;

    for (final attributes in subject.names) {
      final value = attributes[oid];
      if (value != null) return value.toString();
    }
    return null;
  } catch (_) {
    return null;
  }
}
