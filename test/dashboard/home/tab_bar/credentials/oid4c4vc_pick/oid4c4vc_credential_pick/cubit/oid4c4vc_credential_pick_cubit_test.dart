import 'package:altme/dashboard/dashboard.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Oidc4vcCredentialPickCubit', () {
    test('starts with every offered credential picked (#3606)', () {
      expect(Oidc4vcCredentialPickCubit(itemCount: 3).state, [0, 1, 2]);
    });

    test('starts with nothing picked when nothing is offered', () {
      expect(Oidc4vcCredentialPickCubit(itemCount: 0).state, isEmpty);
    });

    blocTest<Oidc4vcCredentialPickCubit, List<int>>(
      'unpicks a picked credential',
      build: () => Oidc4vcCredentialPickCubit(itemCount: 3),
      act: (cubit) => cubit.updateList(1),
      expect: () => [
        [0, 2],
      ],
    );

    blocTest<Oidc4vcCredentialPickCubit, List<int>>(
      'picks an unpicked credential again',
      build: () => Oidc4vcCredentialPickCubit(itemCount: 2),
      act: (cubit) => cubit
        ..updateList(0)
        ..updateList(0),
      expect: () => [
        [1],
        [1, 0],
      ],
    );
  });
}
