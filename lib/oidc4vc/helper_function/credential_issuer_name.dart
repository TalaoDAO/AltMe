import 'dart:convert';

import 'package:altme/app/shared/helper_functions/x509_subject_fields.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/mdoc_proximity/helpers/mdoc_credential_model.dart';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:mdoc/mdoc.dart';

/// Who issued [credential], as its own proofs say, or `null` when they say
/// nothing the user could read.
///
/// - An mdoc: the organisation (else the common name) of the document
///   signer's certificate.
/// - An SD-JWT VC: the same, from the certificate in the `x5c` header, else
///   the host of the `iss` claim.
String? credentialIssuerName(CredentialModel credential) {
  try {
    if (credential.isMdoc) {
      final signed = credential.mdocIssuerSigned;
      if (signed == null) return null;
      final signer = IssuerSigned.fromBase64Url(
        signed,
      ).issuerCertificateChain.firstOrNull;
      return signer == null ? null : _subjectName(base64.encode(signer));
    }
    final jwt = credential.jwt;
    if (jwt == null) return null;
    final token = JWT.decode(jwt);
    final leaf = token.header == null ? null : leafCertFromX5c(token.header!);
    final fromCertificate = leaf == null ? null : _subjectName(leaf);
    if (fromCertificate != null) return fromCertificate;
    final iss = token.payload is Map ? token.payload['iss']?.toString() : null;
    if (iss == null || iss.isEmpty) return null;
    final host = Uri.tryParse(iss)?.host;
    return host == null || host.isEmpty ? iss : host;
  } catch (_) {
    return null;
  }
}

String? _subjectName(String certificate) =>
    x509SubjectField(certificate, oidName: 'organizationName') ??
    x509SubjectField(certificate, oidName: 'commonName');
