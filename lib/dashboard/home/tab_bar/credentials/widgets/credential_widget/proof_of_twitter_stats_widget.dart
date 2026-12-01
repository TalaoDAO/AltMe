import 'package:altme/app/app.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:material_ui/material_ui.dart';

class ProofOfTwitterStatsWidget extends StatelessWidget {
  const ProofOfTwitterStatsWidget({super.key, required this.credentialModel});

  final CredentialModel credentialModel;

  @override
  Widget build(BuildContext context) {
    return CredentialBaseWidget(
      cardBackgroundImagePath: ImageStrings.twitterStatsCard,
      issuerName: credentialModel
          .credentialPreview
          .credentialSubjectModel
          .issuedBy
          ?.name,
      value: '',
      issuanceDate: UiDate.formatDateForCredentialCard(
        credentialModel.credentialPreview.issuanceDate,
      ),
      expirationDate: credentialModel.expirationDate == null
          ? '--'
          : UiDate.formatDateForCredentialCard(credentialModel.expirationDate!),
    );
  }
}
