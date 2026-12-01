import 'package:altme/splash/splash.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

class DrawerAppVersion extends StatelessWidget {
  const DrawerAppVersion({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<SplashCubit, SplashState>(
      builder: (context, state) {
        return Text(
          'Altme: V${state.versionNumber} (${state.buildNumber})',
          style: Theme.of(context).textTheme.bodyLarge,
        );
      },
    );
  }
}
