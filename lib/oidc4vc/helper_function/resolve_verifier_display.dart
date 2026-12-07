import 'package:altme/app/app.dart';
import 'package:trusted_list/trusted_list.dart';

class VerifierDisplayInfo {
  const VerifierDisplayInfo({required this.name});

  final String name;
}

/// Resolves how the verifier should be identified to the user on the
/// verifier-connect and share-information screens.
///
/// - When the authorization request JWT is signed with an x509-bound key
///   (`x5c` header present), the name comes from the commonName (CN) field
///   of the leaf certificate's subject. No logo is shown for verifiers.
/// - Otherwise, falls back to the trusted-list entity name, if any, and
///   finally to the request's host.
VerifierDisplayInfo resolveVerifierDisplay({
  required Map<String, dynamic>? jwtHeader,
  required TrustedEntity? trustedEntity,
  required String fallbackHost,
}) {
  final leafCert = jwtHeader != null ? leafCertFromX5c(jwtHeader) : null;
  final commonName = leafCert != null
      ? x509SubjectField(leafCert, oidName: 'commonName')
      : null;

  final verifierDisplayInfo = VerifierDisplayInfo(
    name: commonName ?? trustedEntity?.name ?? fallbackHost,
  );
  return verifierDisplayInfo;
}
