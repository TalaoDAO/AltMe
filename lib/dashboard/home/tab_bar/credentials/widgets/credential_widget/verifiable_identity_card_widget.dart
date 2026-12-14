import 'package:altme/app/app.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:material_ui/material_ui.dart';

class VerifiableIdCardWidget extends StatelessWidget {
  const VerifiableIdCardWidget({super.key, required this.credentialModel});

  final CredentialModel credentialModel;

  @override
  Widget build(BuildContext context) {
    final verifiableIdCardModel =
        credentialModel.credentialPreview.credentialSubjectModel
            as VerifiableIdCardModel;

    return CredentialBaseWidget(
      cardBackgroundImagePath: ImageStrings.verifiableIdCard,
      issuerName: credentialModel
          .credentialPreview
          .credentialSubjectModel
          .issuedBy
          ?.name,
      value:
          '${verifiableIdCardModel.firstName} '
          '${verifiableIdCardModel.familyName}',
      issuanceDate: UiDate.formatDateForCredentialCard(
        credentialModel.credentialPreview.issuanceDate,
      ),
      expirationDate: credentialModel.expirationDate == null
          ? '--'
          : UiDate.formatDateForCredentialCard(credentialModel.expirationDate!),
    );
  }
}
