import 'package:altme/activity_log/activity_log.dart';
import 'package:altme/app/app.dart';
import 'package:altme/credentials/credentials.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/dashboard/home/tab_bar/credentials/models/activity/activity.dart';
import 'package:altme/key_generator/key_generator.dart';
import 'package:altme/wallet/wallet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jwt_decode/jwt_decode.dart';
import 'package:mocktail/mocktail.dart';
import 'package:oidc4vc/oidc4vc.dart';
import 'package:secure_storage/secure_storage.dart';
import 'package:vc_data_model/vc_data_model.dart';

import '../../test_objects.dart';

const _mnemonic =
    'abandon abandon abandon abandon abandon abandon abandon abandon '
    'abandon abandon abandon about';

const _holderDid = 'did:key:z6MkhaXgBZDvotDkL5257faiztiGiC2QtKLGpbnnEGta2doK';

class _MockCredentialsRepository extends Mock
    implements CredentialsRepository {}

class _MockProfileCubit extends Mock implements ProfileCubit {}

class _MockWalletCubit extends Mock implements WalletCubit {}

class _MockSecureStorageProvider extends Mock
    implements SecureStorageProvider {}

class _MockAdvanceSettingsCubit extends Mock implements AdvanceSettingsCubit {}

class _MockActivityLogManager extends Mock implements ActivityLogManager {}

void main() {
  final keyGenerator = KeyGenerator();
  final vcService = SsiVcService();
  final oidc4vc = Oidc4vciClientFactory.create(OIDC4VCIDraftType.final1);

  Future<CryptoAccountData> account(BlockchainType blockchainType) async {
    final secretKey = await keyGenerator.secretKeyFromMnemonic(
      mnemonic: _mnemonic,
      accountType: blockchainType.accountType,
    );
    final walletAddress = await keyGenerator.walletAddressFromSecretKey(
      secretKey: secretKey,
      accountType: blockchainType.accountType,
    );
    return CryptoAccountData(
      name: 'account',
      secretKey: secretKey,
      walletAddress: walletAddress,
      blockchainType: blockchainType,
    );
  }

  Future<CredentialModel> ownershipCard(BlockchainType blockchainType) async {
    final credential = await generateCryptoAccountOwnershipProof(
      cryptoAccountData: await account(blockchainType),
      vcService: vcService,
      keyGenerator: keyGenerator,
      did: _holderDid,
      customOidc4vcProfile: CustomOidc4VcProfile.initial(),
      oidc4vc: oidc4vc,
      privateKey: const {},
      profileType: ProfileType.custom,
      vcFormatType: VCFormatType.ldpVc,
    );
    expect(credential, isNotNull);
    return credential!;
  }

  group('crypto account ownership credential (ldp_vc)', () {
    // A Tezos tz1 account key is Ed25519: no more did:pkh:tz.
    test('a Tezos account issues it as its did:key, with Ed25519', () async {
      final data = (await ownershipCard(BlockchainType.tezos)).data;
      final proof = data['proof'] as Map<String, dynamic>;
      expect(data['issuer'], startsWith('did:key:z6Mk'));
      expect(proof['type'], 'Ed25519Signature2018');
      expect(proof['verificationMethod'], startsWith('${data['issuer']}#'));
      expect((await vcService.verifyCredential(data)).errors, isEmpty);
    });

    test(
      'an Ethereum account issues it as its did:key, with secp256k1',
      () async {
        final data = (await ownershipCard(BlockchainType.ethereum)).data;
        final proof = data['proof'] as Map<String, dynamic>;
        expect(data['issuer'], startsWith('did:key:zQ3s'));
        expect(proof['type'], 'EcdsaSecp256k1Signature2019');
        expect((await vcService.verifyCredential(data)).errors, isEmpty);
      },
    );
  });

  group('CredentialsCubit.migrateCryptoAccountOwnershipCards', () {
    late _MockCredentialsRepository repository;
    late _MockWalletCubit walletCubit;
    late CredentialsCubit cubit;

    setUpAll(() => registerFallbackValue(TEST_CREDENTIAL));

    setUp(() {
      repository = _MockCredentialsRepository();
      walletCubit = _MockWalletCubit();
      final profileCubit = _MockProfileCubit();
      when(() => profileCubit.state).thenReturn(
        ProfileState(
          model: ProfileModel.empty().copyWith(profileType: ProfileType.custom),
        ),
      );
      when(() => repository.update(any())).thenAnswer((_) async => 1);
      cubit = CredentialsCubit(
        credentialsRepository: repository,
        secureStorageProvider: _MockSecureStorageProvider(),
        vcService: vcService,
        advanceSettingsCubit: _MockAdvanceSettingsCubit(),
        keyGenerator: keyGenerator,
        jwtDecode: JWTDecode(),
        profileCubit: profileCubit,
        oidc4vc: oidc4vc,
        walletCubit: walletCubit,
        activityLogManager: _MockActivityLogManager(),
      );
    });

    tearDown(() => cubit.close());

    /// A card as didkit stored it for a Tezos account: issued by the
    /// account's did:pkh:tz.
    CredentialModel didkitTezosCard(
      CredentialModel card,
      String walletAddress,
    ) {
      final issuer = 'did:pkh:tz:$walletAddress';
      final data = Map<String, dynamic>.of(card.data)
        ..['issuer'] = issuer
        ..['proof'] = {
          'type': 'Ed25519BLAKE2BDigestSize20Base58CheckEncodedSignature2021',
          'proofPurpose': 'assertionMethod',
          'verificationMethod': '$issuer#blockchainAccountId',
        };
      return card.copyWith(
        id: 'didkit-tezos-card',
        data: data,
        profileLinkedId: ProfileType.diipv5.getVCId,
        activities: [Activity(acquisitionAt: DateTime.utc(2025, 3, 4))],
      );
    }

    test(
      'a did:pkh:tz card is re-issued as the did:key of its account',
      () async {
        final tezos = await account(BlockchainType.tezos);
        final oldCard = didkitTezosCard(
          await ownershipCard(BlockchainType.tezos),
          tezos.walletAddress,
        );
        when(
          () => walletCubit.state,
        ).thenReturn(WalletState(cryptoAccount: CryptoAccount(data: [tezos])));
        when(() => repository.findAll()).thenAnswer((_) async => [oldCard]);

        await cubit.migrateCryptoAccountOwnershipCards();

        final updated =
            verify(() => repository.update(captureAny())).captured.single
                as CredentialModel;
        expect(updated.id, oldCard.id);
        expect(updated.profileLinkedId, oldCard.profileLinkedId);
        expect(updated.activities, oldCard.activities);
        expect(updated.data['issuer'], startsWith('did:key:z6Mk'));
        final subject = updated.data['credentialSubject'] as Map;
        expect(subject['id'], _holderDid);
        expect(subject['associatedAddress'], tezos.walletAddress);
        expect(
          (await vcService.verifyCredential(updated.data)).errors,
          isEmpty,
        );
      },
    );

    test('leaves did:key cards and cards of a removed account alone', () async {
      final ethereumCard = await ownershipCard(BlockchainType.ethereum);
      final tezos = await account(BlockchainType.tezos);
      final orphanCard = didkitTezosCard(
        await ownershipCard(BlockchainType.tezos),
        tezos.walletAddress,
      );
      when(() => walletCubit.state).thenReturn(
        WalletState(
          cryptoAccount: CryptoAccount(
            data: [await account(BlockchainType.ethereum)],
          ),
        ),
      );
      when(
        () => repository.findAll(),
      ).thenAnswer((_) async => [ethereumCard, orphanCard, TEST_CREDENTIAL]);

      await cubit.migrateCryptoAccountOwnershipCards();

      verifyNever(() => repository.update(any()));
    });
  });
}
