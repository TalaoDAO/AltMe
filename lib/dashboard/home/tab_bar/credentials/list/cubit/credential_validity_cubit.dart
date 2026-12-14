import 'package:altme/app/app.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Computes the validity of one credential (see `credentialValidity`).
typedef CredentialValidityCheck =
    Future<CredentialStatus> Function(CredentialModel credential);

/// The validity of the credentials shown in the wallet, by credential id.
/// Each credential is checked once for the app session, so its status list
/// is fetched once; a status that could not be checked (offline) is checked
/// again the next time it is asked for.
class CredentialValidityCubit extends Cubit<Map<String, CredentialStatus>> {
  CredentialValidityCubit({required CredentialValidityCheck validity})
    : _validity = validity,
      super(const {});

  final CredentialValidityCheck _validity;
  final Set<String> _checking = {};

  Future<void> check(CredentialModel credential) async {
    final id = credential.id;
    if (state.containsKey(id) || !_checking.add(id)) return;
    try {
      final status = await _validity(credential);
      if (isClosed || status == CredentialStatus.unknown) return;
      emit({...state, id: status});
    } finally {
      _checking.remove(id);
    }
  }
}
