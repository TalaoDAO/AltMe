import 'package:altme/app/shared/enum/enum.dart';
import 'package:altme/app/shared/helper_functions/image_data.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/oidc4vp_transaction/qes_approval/qes_approval_handler.dart';
import 'package:altme/oidc4vp_transaction/transaction_handler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oidc4vc/oidc4vc.dart';

class Parameters {
  static const int multipleCredentialsProcessDelay = 1;

  /// The OpenID4VP 1.0 transaction_data types this app supports.
  static const transactionHandlers = TransactionHandlers([
    QesApprovalHandler(),
  ]);

  // 'false' for talao
  // 'true' for altme
  static const bool walletHandlesCrypto = true;

  static const bool isAIServiceEnabled = true;

  static const AdvanceSettingsState defaultAdvanceSettingsState =
      AdvanceSettingsState(
        isGamingEnabled: true,
        isIdentityEnabled: true,
        isProfessionalEnabled: true,
        isBlockchainAccountsEnabled: true,
        isEducationEnabled: true,
        isSocialMediaEnabled: true,
        isCommunityEnabled: true,
        isOtherEnabled: true,
        isPassEnabled: true,
        isFinanceEnabled: true,
        isHumanityProofEnabled: true,
        isWalletIntegrityEnabled: true,
      );

  static const universalLink = 'https://app.altme.io/app/download';
  static const walletOfferDeepLink = 'altme-openid-credential-offer';
  static const walletPresentationDeepLink = 'altme-openid-vc';

  static const authorizationEndPoint = '$universalLink/authorize';

  //'https://app.talao.co/app/download/callback' for Talao
  // 'https://app.altme.io/app/download/callback' for altme
  static const String redirectUri = '$universalLink/callback';

  static const web3RpcMainnetUrl = 'https://mainnet.infura.io/v3/';

  static const POLYGON_MAIN_NETWORK = 'main';
  static const POLYGON_INFURA_URL = 'https://polygon-mainnet.infura.io/v3/';
  static const INFURA_RDP_URL = 'wss://polygon-mainnet.infura.io/v3/';
  static const ID_STATE_CONTRACT_ADDR =
      '0x624ce98D2d27b20b8f8d521723Df8fC4db71D79D';

  static const POLYGON_TEST_NETWORK = 'mumbai';
  static const INFURA_MUMBAI_URL = 'https://polygon-mumbai.infura.io/v3/';
  static const INFURA_MUMBAI_RDP_URL = 'wss://polygon-mumbai.infura.io/v3/';
  static const MUMBAI_ID_STATE_CONTRACT_ADDR =
      '0x134B1BE34911E39A8397ec6289782989729807a4';

  static const NAMESPACE = 'eip155';
  static const PERSONAL_SIGN = 'personal_sign';
  static const ETH_SIGN = 'eth_sign';
  static const ETH_SIGN_TRANSACTION = 'eth_signTransaction';
  static const ETH_SIGN_TYPE_DATA = 'eth_signTypedData';
  static const ETH_SEND_TRANSACTION = 'eth_sendTransaction';
  static const ETH_SIGN_TYPE_DATA_V4 = 'eth_signTypedData_v4';

  static const evmConnectMethods = [
    PERSONAL_SIGN,
    ETH_SIGN,
    ETH_SIGN,
    ETH_SIGN_TRANSACTION,
    ETH_SIGN_TYPE_DATA,
    ETH_SEND_TRANSACTION,
    ETH_SIGN_TYPE_DATA_V4,
  ];

  static const TEZOS_SIGN = 'tezos_sign';
  static const TEZOS_SEND = 'tezos_send';
  static const TEZOS_GET_ACCOUNTS = 'tezos_getAccounts';

  static const tezosConnectMethods = [
    TEZOS_SIGN,
    TEZOS_SEND,
    TEZOS_GET_ACCOUNTS,
  ];

  static const tezosEvents = <String>[];

  static const chainChanged = 'chainChanged';
  static const accountsChanged = 'accountsChanged';

  static const requiredEvents = [chainChanged, accountsChanged];

  static const optionalEvents = ['message', 'disconnect', 'connect'];

  static const allEvents = [
    ...tezosEvents,
    ...requiredEvents,
    ...optionalEvents,
  ];

  static const String clientId = 'urn:altme:0001';
  static const int maxEntries = 3;

  // 'Talao'for talao
  // 'Altme' for altme
  static const String appName = 'Altme';

  // 'false' for talao
  // 'true' for altme
  static const bool importAndRestoreAtOnboarding = true;

  // false for talao
  // 'true' for altme
  static const bool supportCryptoAccountOwnershipInDiscoverForEnterpriseMode =
      true;

  // false for talao
  // 'true' for altme
  static const bool showChainbornCard = true;

  // false for talao
  // true for altme
  static const bool showTezotopiaCard = true;

  // 'Talao_wallet'for talao
  // 'Altme_wallet' for altme
  static const String walletName = 'Altme_wallet';

  // 'https://app.talao.co/wallet_issuer'for talao
  // 'https://app.altme.io/wallet_issuer' for altme
  static const String walletIssuer = 'https://app.altme.io/wallet_issuer';

  // 'https://app.talao.co/wallet-issuer/.well-known/openid-configuration'for talao
  // 'https://app.altme.io/wallet-issuer/.well-known/openid-configuration' for altme
  static const String walletMetadataForVerifier =
      'https://app.altme.io/wallet-issuer/.well-known/openid-configuration';

  static const DidKeyType didKeyTypeForEbsiV3 = DidKeyType.ebsiv3;
  static const DidKeyType didKeyTypeForEbsiV4 = DidKeyType.ebsiv4;
  static const DidKeyType didKeyTypeForDefault = DidKeyType.edDSA;
  static const DidKeyType didKeyTypeForDutch = DidKeyType.jwkP256;
  static const DidKeyType didKeyTypeForOwfBaselineProfile = DidKeyType.jwkP256;

  static const String trustedListUrl =
      'https://wallet-provider.com/.well-known/trusted-list.json';
  // seed color for the app Theme
  // Altme
  static const Color seedColor = Color(0xff6600FF);
  // Talao
  // static const Color seedColor = Color(0xff1EAADC);

  // ThemeMode.light for talao
  // 'ThemeMode.dark' for altme
  static const ThemeMode defaultTheme = ThemeMode.dark;

  // Used to prevent display
  // This key tells the app to not display the field and it allows use of maps
  // with display of key value. See displayKeyValueFromMap

  static const String doNotDisplayMe = 'doNotDisplayMeMggK5GvU7';

  // Used to display picture on the card. This picture is found in the
  // credential data
  static const pictureOnCardKeyList = ['picture', 'face', 'portrait'];
  static const pictureOnCardValueTypeList = [
    'image/jpeg',
    'image/png',
    jpeg2000MimeType,
  ];

  // The claim, with an image value, shown on the card of the credential
  // details instead of the attribute list: `portrait` in an mdoc, `picture`
  // in an SD-JWT.
  static String portraitKeyFor(String format) =>
      format == VCFormatType.mdoc.vcValue ? 'portrait' : 'picture';

  /// The profile policy (a policy file of `package:oidc4vc`) and mode that
  /// govern the protocol flows of a [ProfileType].
  ///
  /// [ProfileType] alone cannot tell this app's Custom profile from another
  /// app's profile running as `custom`, so each app keeps its own mapping.
  /// `hasWalletAttestation` is false for a profile that has no Wallet
  /// Instance Attestation to present, whatever the authorization server
  /// asks.
  static ({String id, PolicyMode mode, bool hasWalletAttestation}) policyFor(
    ProfileType type,
  ) => switch (type) {
    ProfileType.defaultOne => (
      id: 'core',
      mode: PolicyMode.lenient,
      hasWalletAttestation: false,
    ),
    ProfileType.custom || ProfileType.enterprise || ProfileType.diipv5 => (
      id: 'core',
      mode: PolicyMode.lenient,
      hasWalletAttestation: true,
    ),
    // TODO(hawkbee): lenient until the Light EUDIW mode is decided (#3488).
    ProfileType.EUDIW => (
      id: 'haip',
      mode: PolicyMode.lenient,
      hasWalletAttestation: true,
    ),
  };
}
