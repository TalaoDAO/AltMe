import 'dart:convert';
import 'dart:io';

import 'package:altme/app/app.dart';
import 'package:altme/app/shared/enum/type/language_type.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/lang/cubit/lang_cubit.dart';
import 'package:altme/lang/cubit/lang_state.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../../../helpers/helpers.dart';

class _MockProfileCubit extends MockCubit<ProfileState>
    implements ProfileCubit {}

class _MockLangCubit extends MockCubit<LangState> implements LangCubit {}

CredentialModel _pid() => CredentialModel.fromJson(
  jsonDecode(
        File(
          'test/dashboard/home/tab_bar/credentials/detail/view/fixtures/'
          'pid_sd_jwt_with_portrait.json',
        ).readAsStringSync(),
      )
      as Map<String, dynamic>,
);

void main() {
  late CredentialModel pid;
  late _MockProfileCubit profileCubit;
  late _MockLangCubit langCubit;
  late List<CredentialModel> checked;

  setUp(() {
    pid = _pid();
    profileCubit = _MockProfileCubit();
    when(
      () => profileCubit.state,
    ).thenReturn(ProfileState(model: ProfileModel.empty()));
    langCubit = _MockLangCubit();
    when(() => langCubit.state).thenReturn(
      const LangState(locale: Locale('en'), languageType: LanguageType.phone),
    );
    checked = [];
  });

  Future<void> pumpItem(
    WidgetTester tester,
    CredentialValidityCubit validityCubit,
  ) async {
    await tester.pumpApp(
      Scaffold(
        body: SizedBox(
          width: 180,
          height: 180 / Sizes.credentialAspectRatio,
          child: HomeCredentialItem(credentialModel: pid),
        ),
      ),
      wrapApp: (app) => MultiBlocProvider(
        providers: [
          BlocProvider<ProfileCubit>.value(value: profileCubit),
          BlocProvider<LangCubit>.value(value: langCubit),
          BlocProvider<CredentialValidityCubit>.value(value: validityCubit),
        ],
        child: app,
      ),
    );
    await tester.pump();
  }

  CredentialValidityCubit validityCubit(CredentialStatus status) =>
      CredentialValidityCubit(
        validity: (credential) async {
          checked.add(credential);
          return status;
        },
      );

  group('HomeCredentialItem', () {
    testWidgets('checks the credential and shows it valid', (tester) async {
      await pumpItem(tester, validityCubit(CredentialStatus.active));

      expect(checked, [pid]);
      expect(find.byType(CredentialValidityBadge), findsOneWidget);
      expect(find.text('Card is valid'), findsNothing);
      expect(find.bySemanticsLabel('Card is valid'), findsOneWidget);
    });

    testWidgets('shows an expired credential invalid', (tester) async {
      await pumpItem(tester, validityCubit(CredentialStatus.expired));

      expect(find.text('Card is invalid'), findsNothing);
      expect(find.bySemanticsLabel('Card is invalid'), findsOneWidget);
    });

    testWidgets('shows no dot when the status could not be checked', (
      tester,
    ) async {
      await pumpItem(tester, validityCubit(CredentialStatus.unknown));

      expect(find.text('Card is valid'), findsNothing);
      expect(find.text('Card is invalid'), findsNothing);
    });

    testWidgets('does not check again a credential already checked', (
      tester,
    ) async {
      final cubit = validityCubit(CredentialStatus.active);
      await cubit.check(pid);
      checked.clear();

      await pumpItem(tester, cubit);

      expect(checked, isEmpty);
      expect(find.text('Card is valid'), findsNothing);
      expect(find.bySemanticsLabel('Card is valid'), findsOneWidget);
    });
  });
}
