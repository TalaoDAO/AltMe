import 'package:altme/app/app.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/l10n/l10n.dart';
import 'package:altme/mdoc_proximity/helpers/mdoc_credential_model.dart';
import 'package:altme/oidc4vc/helper_function/credential_issuer_name.dart';
import 'package:material_ui/material_ui.dart';

/// A credential on a presentation screen: its thumbnail, its name, what it
/// is and who issued it, in a card. [trailing] is at the end of the row,
/// e.g. the mark of a credential picked among several.
class CredentialSummaryCard extends StatelessWidget {
  const CredentialSummaryCard({
    required this.credentialModel,
    super.key,
    this.trailing,
    this.onTap,
  });

  final CredentialModel credentialModel;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final displayName = credentialModel.display?.name;
    final name = displayName != null && displayName.isNotEmpty
        ? displayName
        : credentialModel.isMdoc
        ? credentialModel.mdocName
        : credentialModel.getName;
    final description = credentialModel.display?.description;
    final issuer = credentialIssuerName(credentialModel);
    final secondary = theme.textTheme.bodySmall!.copyWith(
      color: colorScheme.onSurfaceVariant,
    );
    return Material(
      color: colorScheme.reviewCard,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            spacing: 16,
            children: [
              SizedBox(
                width: CredentialSelectItem.thumbnailWidth,
                child: ExcludeSemantics(
                  child: CredentialThumbnail(
                    semanticLabel: name,
                    media: CredentialCardImage(
                      credentialModel: credentialModel,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyLarge!.copyWith(
                          fontWeight: FontWeight.w600,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      if (description != null && description.isNotEmpty)
                        Text(
                          description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: secondary,
                        ),
                      if (issuer != null)
                        Text(
                          context.l10n.credentialDetailIssuedBy(issuer),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: secondary,
                        ),
                    ],
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }
}
