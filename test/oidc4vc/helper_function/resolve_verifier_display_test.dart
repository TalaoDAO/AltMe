import 'package:altme/oidc4vc/helper_function/resolve_verifier_display.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trusted_list/trusted_list.dart';

// Self-signed P-256 certificate, subject
// "CN=Verifier Common Name, O=Verifier Org".
const _certWithCommonName =
    'MIIBZzCCAQ0CFFK2gpTNJBnYXAetgnXeiF/k9p+iMAoGCCqGSM49BAMCMDYxHTAbBgNVBAMM'
    'FFZlcmlmaWVyIENvbW1vbiBOYW1lMRUwEwYDVQQKDAxWZXJpZmllciBPcmcwHhcNMjYxMjA3'
    'MTIyNzQ5WhcNMzYxMjA0MTIyNzQ5WjA2MR0wGwYDVQQDDBRWZXJpZmllciBDb21tb24gTmFt'
    'ZTEVMBMGA1UECgwMVmVyaWZpZXIgT3JnMFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEQ3cx'
    'THV9U9IV4KZNcWf2F6OyFYxflyLYMknImbPAupcgtchjSl+uStf/4w+5cmthHvIJYho3tg0f'
    'Pjcy3LBfpzAKBggqhkjOPQQDAgNIADBFAiBLS7jMpN+d00Zwc64IU+q5sZ4gAg3/pugbB1t2'
    '9CSeMgIhAPlw4x/VcMdNxH9rmAOFHerLAIKPBfCFiy2Oip8cyyCm';

// Subject "O=Verifier Org Only": no commonName.
const _certWithoutCommonName =
    'MIIBMjCB2QIUDrtdF3XZ9r7j4bBgKSSIhnA8BWswCgYIKoZIzj0EAwIwHDEaMBgGA1UECgwR'
    'VmVyaWZpZXIgT3JnIE9ubHkwHhcNMjYxMjA3MTIyNzQ5WhcNMzYxMjA0MTIyNzQ5WjAcMRow'
    'GAYDVQQKDBFWZXJpZmllciBPcmcgT25seTBZMBMGByqGSM49AgEGCCqGSM49AwEHA0IABBlV'
    'vEs758+juQPnN8dRhfOACpO4OE4oKJ8d/SGIdR0bYYic8CkTxxmJ9hurES6sIPK/6PNuWLtw'
    'q3OluthJYwgwCgYIKoZIzj0EAwIDSAAwRQIgCq47YlOFCM9tiEMuNRF2PE0SSuMmeOD+gjrN'
    '5ZPc7fgCIQD3BYLT41dvBITgqyavrvxiPOEVjdPjBrsi9KiQ6uGD+w==';

void main() {
  final trustedEntity = TrustedEntity(
    id: 'did:web:verifier.example',
    type: TrustedEntityType.verifier,
    name: 'Trusted Verifier',
    vcTypes: const ['PID'],
  );

  group('resolveVerifierDisplay', () {
    test('uses the commonName of the leaf certificate over the '
        'organizationName and the trusted entity', () {
      final display = resolveVerifierDisplay(
        jwtHeader: {
          'x5c': [_certWithCommonName],
        },
        trustedEntity: trustedEntity,
        fallbackHost: 'verifier.example',
      );

      expect(display.name, 'Verifier Common Name');
    });

    test('falls back to the trusted entity name when the leaf certificate '
        'has no commonName', () {
      final display = resolveVerifierDisplay(
        jwtHeader: {
          'x5c': [_certWithoutCommonName],
        },
        trustedEntity: trustedEntity,
        fallbackHost: 'verifier.example',
      );

      expect(display.name, 'Trusted Verifier');
    });

    test('falls back to the trusted entity name without x5c', () {
      final display = resolveVerifierDisplay(
        jwtHeader: {'alg': 'ES256'},
        trustedEntity: trustedEntity,
        fallbackHost: 'verifier.example',
      );

      expect(display.name, 'Trusted Verifier');
    });

    test('falls back to the host without header nor trusted entity', () {
      final display = resolveVerifierDisplay(
        jwtHeader: null,
        trustedEntity: null,
        fallbackHost: 'verifier.example',
      );

      expect(display.name, 'verifier.example');
    });
  });

  VerifierDisplayInfo resolve(Map<String, dynamic>? clientMetadata) =>
      resolveVerifierDisplay(
        jwtHeader: null,
        trustedEntity: null,
        fallbackHost: 'verifier.example',
        clientMetadata: clientMetadata,
      );

  group('resolveVerifierDisplay logo', () {
    test('takes the logo_uri of the client metadata', () {
      final info = resolve({'logo_uri': 'https://verifier.example/logo.png'});
      expect(info.name, 'verifier.example');
      expect(info.logoUri, 'https://verifier.example/logo.png');
    });

    test('has no logo without client metadata or logo_uri', () {
      expect(resolve(null).logoUri, isNull);
      expect(resolve({'client_name': 'x'}).logoUri, isNull);
    });

    test('ignores a logo_uri that is not an http(s) address', () {
      expect(resolve({'logo_uri': 'file:///etc/passwd'}).logoUri, isNull);
      expect(
        resolve({'logo_uri': 'data:image/png;base64,AAAA'}).logoUri,
        isNull,
      );
      expect(resolve({'logo_uri': 42}).logoUri, isNull);
    });
  });
}
