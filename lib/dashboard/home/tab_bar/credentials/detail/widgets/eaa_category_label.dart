import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oidc4vc/oidc4vc.dart';
import 'package:vc_data_model/vc_data_model.dart';

/// The ETSI TS 119 472-1 category of a `vc+jwt` credential, when it is a
/// qualified EAA or a PuB-EAA (read from its `type`); nothing otherwise.
class EaaCategoryLabel extends StatelessWidget {
  const EaaCategoryLabel({super.key, required this.credentialModel});

  final CredentialModel credentialModel;

  @override
  Widget build(BuildContext context) {
    if (credentialModel.getFormat != VCFormatType.vcJwt.vcValue) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    final label = switch (EaaCategory.of(credentialModel.data)) {
      EaaCategory.qeaa => l10n.qualifiedEaa,
      EaaCategory.pubEaa => l10n.pubEaa,
      EaaCategory.eaa => null,
    };
    if (label == null) return const SizedBox.shrink();
    return Row(
      spacing: 8,
      children: [
        Icon(
          Icons.verified_outlined,
          size: 20,
          color: Theme.of(context).colorScheme.primary,
        ),
        Expanded(
          child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
        ),
      ],
    );
  }
}
