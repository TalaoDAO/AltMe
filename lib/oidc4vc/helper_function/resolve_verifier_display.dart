import 'package:altme/app/app.dart';
import 'package:trusted_list/trusted_list.dart';

class VerifierDisplayInfo {
  const VerifierDisplayInfo({required this.name, this.logoUri});

  final String name;

  /// The `logo_uri` of the request's `client_metadata`, when it is an
  /// http(s) address.
  final String? logoUri;
}

/// Resolves how the verifier should be identified to the user on the
/// verifier-connect and share-information screens.
///
/// - When the authorization request JWT is signed with an x509-bound key
///   (`x5c` header present), the name comes from the commonName (CN) field
///   of the leaf certificate's subject.
/// - Otherwise, falls back to the trusted-list entity name, if any, and
///   finally to the request's host.
/// - The logo is the `logo_uri` the verifier declares in its
///   `client_metadata`: the verifier states it itself, so it says nothing
///   about trust.
VerifierDisplayInfo resolveVerifierDisplay({
  required Map<String, dynamic>? jwtHeader,
  required TrustedEntity? trustedEntity,
  required String fallbackHost,
  Map<String, dynamic>? clientMetadata,
}) {
  final leafCert = jwtHeader != null ? leafCertFromX5c(jwtHeader) : null;
  final commonName = leafCert != null
      ? x509SubjectField(leafCert, oidName: 'commonName')
      : null;

  final verifierDisplayInfo = VerifierDisplayInfo(
    name: commonName ?? trustedEntity?.name ?? fallbackHost,
    logoUri: _httpUri(clientMetadata?['logo_uri']),
  );
  return verifierDisplayInfo;
}

String? _httpUri(Object? value) {
  if (value is! String) return null;
  final uri = Uri.tryParse(value);
  if (uri == null || !(uri.isScheme('https') || uri.isScheme('http'))) {
    return null;
  }
  return value;
}
