import 'package:altme/app/app.dart';
import 'package:altme/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

extension CredentialStatusExtension on CredentialStatus {
  /// Valid (true) or Invalid (false) as the holder sees it; null when the
  /// status could not be checked (offline, pending).
  bool? get isValid {
    switch (this) {
      case CredentialStatus.active:
      case CredentialStatus.noStatus:
        return true;
      case CredentialStatus.expired:
      case CredentialStatus.invalidStatus:
      case CredentialStatus.invalidSignature:
      case CredentialStatus.statusListInvalidSignature:
        return false;
      case CredentialStatus.pending:
      case CredentialStatus.unknown:
        return null;
    }
  }

  String message(BuildContext context) {
    final l10n = context.l10n;
    switch (this) {
      case CredentialStatus.active:
        return l10n.cardIsValid;
      case CredentialStatus.expired:
        return l10n.cardIsExpired;
      case CredentialStatus.invalidSignature:
        return l10n.signatureIsInvalid;
      case CredentialStatus.pending:
        return l10n.cardsPending;
      case CredentialStatus.unknown:
        return l10n.unknown;
      case CredentialStatus.invalidStatus:
        return l10n.statusIsInvalid;
      case CredentialStatus.statusListInvalidSignature:
        return l10n.statuslListSignatureFailed;
      case CredentialStatus.noStatus:
        return '';
    }
  }

  IconData get icon {
    switch (this) {
      case CredentialStatus.active:
        return Icons.check_circle;
      case CredentialStatus.invalidStatus:
      case CredentialStatus.expired:
      case CredentialStatus.pending:
      case CredentialStatus.unknown:
      case CredentialStatus.invalidSignature:
      case CredentialStatus.statusListInvalidSignature:
      case CredentialStatus.noStatus:
        return Icons.circle_outlined;
    }
  }

  Color color(BuildContext context) {
    switch (this) {
      case CredentialStatus.active:
        return Colors.green;
      case CredentialStatus.invalidStatus:
      case CredentialStatus.expired:
      case CredentialStatus.pending:
      case CredentialStatus.unknown:
      case CredentialStatus.invalidSignature:
      case CredentialStatus.statusListInvalidSignature:
      case CredentialStatus.noStatus:
        return Theme.of(context).colorScheme.error;
    }
  }
}
