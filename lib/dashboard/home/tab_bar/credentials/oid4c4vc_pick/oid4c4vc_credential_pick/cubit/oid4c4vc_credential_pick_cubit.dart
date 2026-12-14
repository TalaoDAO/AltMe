import 'package:flutter_bloc/flutter_bloc.dart';

/// The indexes of the offered credentials picked on the "Add credential(s)
/// to your wallet?" screen.
///
/// Every offered credential starts picked (#3606): the user unticks those
/// they do not want.
class Oidc4vcCredentialPickCubit extends Cubit<List<int>> {
  Oidc4vcCredentialPickCubit({required int itemCount})
    : super(List<int>.generate(itemCount, (index) => index));

  void updateList(int index) {
    final newList = List<int>.from(state);
    if (newList.contains(index)) {
      newList.remove(index);
    } else {
      newList.add(index);
    }
    emit(newList);
  }
}
