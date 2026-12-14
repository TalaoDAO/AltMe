import 'package:altme/app/app.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// The validity badge of the credential, followed by the reason when it is
/// invalid or could not be checked.
class CredentialActiveStatus extends StatelessWidget {
  const CredentialActiveStatus({super.key, required this.credentialStatus});

  final CredentialStatus? credentialStatus;

  @override
  Widget build(BuildContext context) {
    final status = credentialStatus;
    if (status == null) return const SizedBox.shrink();

    final reason = (status.isValid ?? false) ? '' : status.message(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            CredentialValidityBadge(credentialStatus: status),
            if (reason.isNotEmpty)
              Text(
                reason,
                style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
          ],
        ),
        if (context.read<ProfileCubit>().state.model.isDeveloperMode)
          Text('Status label: ${status.name}'),
      ],
    );
  }
}
