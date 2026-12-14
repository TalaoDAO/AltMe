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

// Subject "C=FR, O=Verifier Org, organizationIdentifier=NTRFR-000000000,
// CN=Verifier Common Name": the layout of EUDI access certificates (the
// haip/3 verifier's), with an organizationIdentifier (2.5.4.97) x509_plus has
// no name for.
const _certWithOrganizationIdentifier =
    'MIIBtjCCAVsCFGpQ1IhZItWrqnGXdDGBPQoW3Dd/MAoGCCqGSM49BAMCMF0xCzAJBgNVBAYT'
    'AkZSMRUwEwYDVQQKDAxWZXJpZmllciBPcmcxGDAWBgNVBGEMD05UUkZSLTAwMDAwMDAwMDEd'
    'MBsGA1UEAwwUVmVyaWZpZXIgQ29tbW9uIE5hbWUwHhcNMjYxMjE0MDkxMzU4WhcNMzYxMjEx'
    'MDkxMzU4WjBdMQswCQYDVQQGEwJGUjEVMBMGA1UECgwMVmVyaWZpZXIgT3JnMRgwFgYDVQRh'
    'DA9OVFJGUi0wMDAwMDAwMDAxHTAbBgNVBAMMFFZlcmlmaWVyIENvbW1vbiBOYW1lMFkwEwYH'
    'KoZIzj0CAQYIKoZIzj0DAQcDQgAEggYpFN5mbbmxXnnjBaHGw35WZPeQYgZgMk5c4/hmX7td'
    'kca+DU5hO8BtqEIyxmDqiEtgBFwTuZnlHX3bJpBhszAKBggqhkjOPQQDAgNJADBGAiEA9ZYZ'
    'ixAR6HC7ImGfiYmXJU8sZT8RqpsxIPE1v+B6KpcCIQCIrMvetDoOhtHEG9+BP5masvjLB9aZ'
    'gLsNal4w0D5Rmg==';

// Subject "C=FR, organizationIdentifier=NTRFR-000000000,
// CN=Verifier Common Name": no organizationName, and the commonName after a
// field x509_plus has no name for.
const _certWithoutOrganizationName =
    'MIIBhjCCAS0CFECcvJAAXd7ZwtfkdTYsn2LjUJLwMAoGCCqGSM49BAMCMEYxCzAJBgNVBAYT'
    'AkZSMRgwFgYDVQRhDA9OVFJGUi0wMDAwMDAwMDAxHTAbBgNVBAMMFFZlcmlmaWVyIENvbW1v'
    'biBOYW1lMB4XDTI2MTIxNDA5NTU1N1oXDTM2MTIxMTA5NTU1N1owRjELMAkGA1UEBhMCRlIx'
    'GDAWBgNVBGEMD05UUkZSLTAwMDAwMDAwMDEdMBsGA1UEAwwUVmVyaWZpZXIgQ29tbW9uIE5h'
    'bWUwWTATBgcqhkjOPQIBBggqhkjOPQMBBwNCAASCBikU3mZtubFeeeMFocbDflZk95BiBmAy'
    'Tlzj+GZfu12Rxr4NTmE7wG2oQjLGYOqIS2AEXBO5meUdfdsmkGGzMAoGCCqGSM49BAMCA0cA'
    'MEQCIA/HU0HAQox+6BV1q/gCOxYgBL4h5LupCN0Yr6ICYKkSAiBSGPlIoU0O+ehTZrUYjYiY'
    'F65Q1YxX6h/sU1hLRsm0OQ==';

// Subject "C=FR, OU=Verifier Unit": neither organizationName nor commonName.
const _certWithoutName =
    'MIIBQzCB6wIUSPvJnccSBMYWxusg1g8Tbs7CzIEwCgYIKoZIzj0EAwIwJTELMAkGA1UEBhMC'
    'RlIxFjAUBgNVBAsMDVZlcmlmaWVyIFVuaXQwHhcNMjYxMjE0MDk1NTU3WhcNMzYxMjExMDk1'
    'NTU3WjAlMQswCQYDVQQGEwJGUjEWMBQGA1UECwwNVmVyaWZpZXIgVW5pdDBZMBMGByqGSM49'
    'AgEGCCqGSM49AwEHA0IABIIGKRTeZm25sV554wWhxsN+VmT3kGIGYDJOXOP4Zl+7XZHGvg1O'
    'YTvAbahCMsZg6ohLYARcE7mZ5R192yaQYbMwCgYIKoZIzj0EAwIDRwAwRAIgbxd8AB1zptko'
    'lmhdYI4Y2Ge7ubzOwDhfBC+fLfnin5gCID1HDZ+Hf5gUG/15kP95vKaoDrzD6oDeMrPy3RLj'
    '47Ke';

void main() {
  final trustedEntity = TrustedEntity(
    id: 'did:web:verifier.example',
    type: TrustedEntityType.verifier,
    name: 'Trusted Verifier',
    vcTypes: const ['PID'],
  );

  group('resolveVerifierDisplay', () {
    test('uses the organizationName of the leaf certificate over the '
        'commonName and the trusted entity', () {
      final display = resolveVerifierDisplay(
        jwtHeader: {
          'x5c': [_certWithCommonName],
        },
        trustedEntity: trustedEntity,
        fallbackHost: 'verifier.example',
      );

      expect(display.name, 'Verifier Org');
    });

    test('uses the organizationName of an access certificate, not the '
        'client_id (#3609)', () {
      final display = resolveVerifierDisplay(
        jwtHeader: {
          'x5c': [_certWithOrganizationIdentifier],
        },
        trustedEntity: null,
        fallbackHost: 'x509_hash:5U_GlPuylgcpgM8YMXFE3VbjKgmj',
      );

      expect(display.name, 'Verifier Org');
    });

    test('uses the organizationName when the leaf certificate has no '
        'commonName', () {
      final display = resolveVerifierDisplay(
        jwtHeader: {
          'x5c': [_certWithoutCommonName],
        },
        trustedEntity: trustedEntity,
        fallbackHost: 'verifier.example',
      );

      expect(display.name, 'Verifier Org Only');
    });

    test('falls back to the commonName, read after a subject field '
        'x509_plus cannot name, when there is no organizationName', () {
      final display = resolveVerifierDisplay(
        jwtHeader: {
          'x5c': [_certWithoutOrganizationName],
        },
        trustedEntity: trustedEntity,
        fallbackHost: 'verifier.example',
      );

      expect(display.name, 'Verifier Common Name');
    });

    test('falls back to the trusted entity name when the leaf certificate '
        'has neither organizationName nor commonName', () {
      final display = resolveVerifierDisplay(
        jwtHeader: {
          'x5c': [_certWithoutName],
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
