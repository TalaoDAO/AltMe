import 'package:altme/app/app.dart';
import 'package:altme/dashboard/home/tab_bar/credentials/models/activity/activity.dart';
import 'package:altme/l10n/l10n.dart';

import 'package:material_ui/material_ui.dart';

class ActivityWidget extends StatelessWidget {
  const ActivityWidget({
    super.key,
    required this.activity,
    required this.showVertically,
  });

  final Activity activity;
  final bool showVertically;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final titleColor = Theme.of(context).colorScheme.onSurface;
    final valueColor = Theme.of(context).colorScheme.onSurface;
    final presentation = activity.presentation;
    final acquisitionAt = activity.acquisitionAt;
    // In a card of rows on the details screen: one row per label and value.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (presentation != null) ...[
          CredentialField(
            title: l10n.credentialDetailsOrganisation,
            value: presentation.issuer.preferredName,
            titleColor: titleColor,
            valueColor: valueColor,
            padding: EdgeInsets.zero,
            showVertically: showVertically,
          ),
          CredentialField(
            title: l10n.credentialDetailsPresented,
            value: UiDate.formatDate(presentation.presentedAt),
            titleColor: titleColor,
            valueColor: valueColor,
            padding: EdgeInsets.zero,
            showVertically: showVertically,
          ),
          CredentialField(
            title: l10n.credentialDetailsOrganisationDetail,
            value:
                presentation.issuer.organizationInfo.currentAddress.isNotEmpty
                ? presentation.issuer.organizationInfo.currentAddress
                : presentation.issuer.organizationInfo.website,
            titleColor: titleColor,
            valueColor: valueColor,
            padding: EdgeInsets.zero,
            showVertically: showVertically,
          ),
        ],
        if (acquisitionAt != null)
          CredentialField(
            title: l10n.credentialDetailsInWalletSince,
            value: UiDate.formatDate(acquisitionAt),
            titleColor: titleColor,
            valueColor: valueColor,
            padding: EdgeInsets.zero,
            showVertically: showVertically,
          ),
      ],
    );
  }
}
