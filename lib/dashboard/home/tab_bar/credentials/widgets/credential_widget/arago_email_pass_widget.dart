import 'package:altme/app/app.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:material_ui/material_ui.dart';

class AragoEmailPassWidget extends StatelessWidget {
  const AragoEmailPassWidget({super.key, required this.credentialModel});

  final CredentialModel credentialModel;

  @override
  Widget build(BuildContext context) {
    return const CredentialBaseWidget(
      cardBackgroundImagePath: ImageStrings.aragoEmailProof,
      expirationDate: '--',
    );
  }
}
