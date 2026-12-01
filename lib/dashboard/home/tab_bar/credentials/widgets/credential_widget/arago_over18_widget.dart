import 'package:altme/app/app.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:material_ui/material_ui.dart';

class AragoOver18Widget extends StatelessWidget {
  const AragoOver18Widget({super.key, required this.credentialModel});
  final CredentialModel credentialModel;

  @override
  Widget build(BuildContext context) {
    return const CredentialBaseWidget(
      cardBackgroundImagePath: ImageStrings.aragoOver18,
      expirationDate: '--',
    );
  }
}
