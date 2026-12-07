import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:altme/app/app.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';

CredentialModel _credential() => CredentialModel.fromJson(
  jsonDecode(
        File(
          'test/dashboard/home/tab_bar/credentials/detail/view/fixtures/'
          'pid_sd_jwt_with_portrait.json',
        ).readAsStringSync(),
      )
      as Map<String, dynamic>,
);

void main() {
  late CredentialModel credential;
  late List<CredentialStatus> results;
  late int calls;

  setUp(() {
    credential = _credential();
    results = [CredentialStatus.active];
    calls = 0;
  });

  CredentialValidityCubit buildCubit() =>
      CredentialValidityCubit(validity: (_) async => results[calls++]);

  group('CredentialValidityCubit', () {
    test('starts with no status', () {
      expect(buildCubit().state, isEmpty);
    });

    blocTest<CredentialValidityCubit, Map<String, CredentialStatus>>(
      'stores the validity of a credential by its id',
      build: buildCubit,
      act: (cubit) => cubit.check(credential),
      expect: () => [
        {credential.id: CredentialStatus.active},
      ],
    );

    blocTest<CredentialValidityCubit, Map<String, CredentialStatus>>(
      'checks a credential once for the session',
      build: buildCubit,
      act: (cubit) async {
        await cubit.check(credential);
        await cubit.check(credential);
      },
      expect: () => [
        {credential.id: CredentialStatus.active},
      ],
      verify: (_) => expect(calls, 1),
    );

    test('shares one check between overlapping calls', () async {
      final completer = Completer<CredentialStatus>();
      var overlappingCalls = 0;
      final cubit = CredentialValidityCubit(
        validity: (_) {
          overlappingCalls++;
          return completer.future;
        },
      );

      final first = cubit.check(credential);
      final second = cubit.check(credential);
      completer.complete(CredentialStatus.expired);
      await Future.wait([first, second]);

      expect(overlappingCalls, 1);
      expect(cubit.state, {credential.id: CredentialStatus.expired});
    });

    blocTest<CredentialValidityCubit, Map<String, CredentialStatus>>(
      'checks again a credential that could not be checked (offline)',
      setUp: () =>
          results = [CredentialStatus.unknown, CredentialStatus.invalidStatus],
      build: buildCubit,
      act: (cubit) async {
        await cubit.check(credential);
        await cubit.check(credential);
      },
      expect: () => [
        {credential.id: CredentialStatus.invalidStatus},
      ],
      verify: (_) => expect(calls, 2),
    );
  });
}
