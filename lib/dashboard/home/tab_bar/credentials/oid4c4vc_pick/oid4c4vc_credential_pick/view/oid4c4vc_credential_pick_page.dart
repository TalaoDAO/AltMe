import 'package:altme/app/app.dart';
import 'package:altme/app/shared/helper_functions/value_type_if_null.dart';
import 'package:altme/credentials/credentials.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/l10n/l10n.dart';
import 'package:altme/ldp_vc/ldp_vc.dart';
import 'package:altme/oidc4vc/model/credential_acceptance_data.dart';
import 'package:altme/oidc4vc/widget/claim_rows.dart';
import 'package:altme/selective_disclosure/selective_disclosure.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oidc4vc/oidc4vc.dart';

/// "Add credential(s) to your wallet?" - shown once every offered
/// credential has been fetched (claims already known), letting the user
/// pick which of them to record, per ticket #3506.
class Oidc4vcCredentialPickPage extends StatelessWidget {
  const Oidc4vcCredentialPickPage({
    super.key,
    required this.items,
    required this.issuerName,
    required this.isTrusted,
    required this.uri,
    required this.oidc4vcParameters,
    this.issuerLogoUri,
  });

  final List<CredentialAcceptanceItem> items;
  final String issuerName;

  /// Logo from the issuer's `display` metadata, when it has one.
  final String? issuerLogoUri;
  final bool isTrusted;
  final Uri uri;
  final Oidc4vcParameters oidc4vcParameters;

  static Route<dynamic> route({
    required List<CredentialAcceptanceItem> items,
    required String issuerName,
    required bool isTrusted,
    required Uri uri,
    required Oidc4vcParameters oidc4vcParameters,
    String? issuerLogoUri,
  }) => MaterialPageRoute<void>(
    builder: (context) => Oidc4vcCredentialPickPage(
      items: items,
      issuerName: issuerName,
      issuerLogoUri: issuerLogoUri,
      isTrusted: isTrusted,
      uri: uri,
      oidc4vcParameters: oidc4vcParameters,
    ),
    settings: const RouteSettings(name: '/Oidc4vcCredentialPickPage'),
  );

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => Oidc4vcCredentialPickCubit(itemCount: items.length),
      child: Oidc4vcCredentialPickView(
        items: items,
        issuerName: issuerName,
        issuerLogoUri: issuerLogoUri,
        isTrusted: isTrusted,
        uri: uri,
        oidc4vcParameters: oidc4vcParameters,
      ),
    );
  }
}

class Oidc4vcCredentialPickView extends StatelessWidget {
  const Oidc4vcCredentialPickView({
    super.key,
    required this.items,
    required this.issuerName,
    required this.isTrusted,
    required this.uri,
    required this.oidc4vcParameters,
    this.issuerLogoUri,
  });

  final List<CredentialAcceptanceItem> items;
  final String issuerName;

  /// Logo from the issuer's `display` metadata, when it has one.
  final String? issuerLogoUri;
  final bool isTrusted;
  final Uri uri;
  final Oidc4vcParameters oidc4vcParameters;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colorScheme = Theme.of(context).colorScheme;

    return BlocListener<QRCodeScanCubit, QRCodeScanState>(
      listener: (context, state) {
        if (state.status == QrScanStatus.goBack) {
          Navigator.of(context).pop();
        }
      },
      child: BlocBuilder<Oidc4vcCredentialPickCubit, List<int>>(
        builder: (context, state) {
          return BasePage(
            title: l10n.credentialPickSelectTitle,
            titleAlignment: Alignment.topCenter,
            appBarHeight: 64,
            // A placeholder at the start keeps the close button at the end.
            titleLeading: const SizedBox(width: 48),
            titleTrailing: IconButton(
              tooltip: l10n.close,
              icon: const Icon(Icons.close),
              color: colorScheme.onSurface,
              onPressed: () => Navigator.of(context).pop(),
            ),
            backgroundColor: colorScheme.reviewBackground,
            appBarBackgroundColor: colorScheme.reviewBackground,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: <Widget>[
                EntityCard(
                  label: l10n.issuedByLabel,
                  name: issuerName,
                  leading: issuerLogoUri == null
                      ? null
                      : EntityLogo(logoUri: issuerLogoUri!),
                  // Trusted or not, the mark sits in the same place; its
                  // words are for screen readers.
                  trailing: TrustedMark(
                    isTrusted: isTrusted,
                    label: isTrusted
                        ? l10n.trustedIssuerLabel
                        : l10n.issuerNotVerifiedLabel,
                  ),
                ),
                if (!isTrusted)
                  Text(
                    l10n.issuerNotVerifiedDescription,
                    style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ReviewSectionTitle(l10n.credentialPickAvailable),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colorScheme.reviewCard,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var index = 0; index < items.length; index++) ...[
                          if (index > 0)
                            Divider(
                              height: 1,
                              thickness: 1,
                              color: colorScheme.reviewBackground,
                            ),
                          _PickItem(
                            item: items[index],
                            selected: state.contains(index),
                            onTap: () => context
                                .read<Oidc4vcCredentialPickCubit>()
                                .updateList(index),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
            navigation: SafeArea(
              child: Container(
                padding: const EdgeInsets.all(16),
                child: MyElevatedButton(
                  onPressed: state.isEmpty
                      ? null
                      : () async {
                          if (state.isEmpty) return;

                          final credentialsCubit = context
                              .read<CredentialsCubit>();
                          final lastSelected = state.reduce(
                            (a, b) => a > b ? a : b,
                          );

                          for (final index in state) {
                            final copies = items[index].credentialModels;
                            for (final credential in copies) {
                              await credentialsCubit.insertCredential(
                                credential: credential,
                                showStatus: true,
                                showMessage:
                                    index == lastSelected &&
                                    credential == copies.last,
                                uri: uri,
                              );
                            }
                          }

                          if (context.mounted) Navigator.of(context).pop();
                        },
                  text: l10n.accept,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// One offered credential: its thumbnail, its name, a check box, and the
/// data it holds, each value in bold at the end of its label's row.
class _PickItem extends StatelessWidget {
  const _PickItem({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final CredentialAcceptanceItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final credential = item.credentialModel;
    final profileSetting = context
        .read<ProfileCubit>()
        .state
        .model
        .profileSetting;

    String? credentialImage;
    if (credential.credentialSupported?['claims'] != null) {
      credentialImage = SelectiveDisclosure(credential).getPicture;
    }
    if (credential.format == 'ldp_vc') {
      credentialImage = LdpVc(credential).getPicture;
    }

    // Shown on the default card, so left out of the claims listed below it.
    final showPortrait =
        credentialImage == null &&
        CredentialDisplay.portraitSubjectTypes.contains(
          credential
              .credentialPreview
              .credentialSubjectModel
              .credentialSubjectType,
        );

    final copies = item.credentialModels.length;
    return CredentialSelectItem(
      title: item.credentialDisplayName,
      selected: selected,
      onChanged: (_) => onTap(),
      thumbnail: CredentialThumbnail(
        semanticLabel: item.credentialDisplayName,
        badge: copies > 1 ? BatchCountBadge(count: copies, small: true) : null,
        media: credentialImage != null
            ? PictureDisplay(credentialImage: credentialImage)
            : CredentialDisplay(
                credentialModel: credential,
                credDisplayType: CredDisplayType.List,
                profileSetting: profileSetting,
                isDiscover: false,
                showPortrait: showPortrait,
              ),
      ),
      details: item.claims.isEmpty
          ? null
          : ClaimRows(
              // The portrait is on the card already.
              claims: [
                for (final claim in item.claims)
                  if (!showPortrait || valueTypeIfNull(claim.value) == null)
                    claim,
              ],
            ),
    );
  }
}
